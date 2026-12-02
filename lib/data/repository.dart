import 'package:sqflite/sqflite.dart';

import '../core/format.dart';
import 'database.dart';
import 'models.dart';

/// Limite padrão para o alerta de estoque baixo (RF06 do relatório).
const int estoqueBaixoLimite = 10;

/// Formas de pagamento aceitas pelo banco (gatilho trg_pedidos_forma_pagamento).
const List<String> formasPagamento = ['Pix', 'Transferência', 'Boleto'];

/// Usuário logado na sessão atual.
class Sessao {
  static Usuario? usuario;
  static bool get ehAdministradora => usuario?.perfil == 'administradora';
}

/// Todas as regras de negócio e consultas do app ficam aqui.
class Repo {
  Future<Database> get _db => AppDatabase.instance.db;

  int _primeiroInt(List<Map<String, Object?>> linhas) =>
      linhas.isEmpty ? 0 : (linhas.first.values.first as num).toInt();

  String _semArroba(String s) => s.replaceAll('@', '').trim().toLowerCase();

  /// Traduz erros do SQLite (inclusive os dos gatilhos do banco) para texto amigável.
  Exception _erroBanco(DatabaseException e) {
    final m = RegExp(r'\((.+?)\s*\(code \d+').firstMatch(e.toString());
    final texto = m?.group(1);
    if (texto != null && !texto.contains('constraint failed')) return Exception(texto);
    return Exception('O banco de dados recusou a operação. Confira os dados informados.');
  }

  // ------------------------------------------------------------------ login
  Future<Usuario?> login(String email, String senha) async {
    final db = await _db;
    final r = await db.query(
      'usuarios',
      where: 'LOWER(email) = ?',
      whereArgs: [email.trim().toLowerCase()],
      limit: 1,
    );
    if (r.isEmpty) return null;
    final u = r.first;
    if (!confereSenha(senha, u['senha'] as String)) return null;
    return Usuario(
      id: u['id_login'] as int,
      nome: (u['nome'] as String?) ?? 'Usuário',
      email: u['email'] as String,
      perfil: u['perfil'] as String,
    );
  }

  // ---------------------------------------------------- livro de movimentações
  /// Única porta de mudança de saldo: soma [delta] (com sinal) ao estoque e grava a
  /// linha em `movimentacoes_estoque`, tudo na transação de quem chamou.
  /// Tipos usados (mesmos do sistema web): entrada_inicial, ajuste_manual, venda,
  /// estorno_cancelamento, estorno_pedido_pago.
  Future<int> _mover(
    DatabaseExecutor txn,
    int idProduto,
    int delta,
    String tipo, {
    String? motivo,
    int? idPedido,
  }) async {
    final n = delta < 0
        ? await txn.rawUpdate(
            'UPDATE produtos SET quantidade_estoque = quantidade_estoque - ? '
            'WHERE id_produto = ? AND quantidade_estoque >= ?',
            [-delta, idProduto, -delta],
          )
        : await txn.rawUpdate(
            'UPDATE produtos SET quantidade_estoque = quantidade_estoque + ? WHERE id_produto = ?',
            [delta, idProduto],
          );
    if (n != 1) {
      throw Exception('Estoque insuficiente: o saldo mudou enquanto a operação era registrada.');
    }
    final saldo = _primeiroInt(await txn.rawQuery(
        'SELECT quantidade_estoque FROM produtos WHERE id_produto = ?', [idProduto]));
    await txn.insert('movimentacoes_estoque', {
      'id_produto': idProduto,
      'tipo': tipo,
      'quantidade': delta,
      'saldo_apos': saldo,
      'motivo': motivo,
      'id_pedido': idPedido,
      'id_login': Sessao.usuario?.id,
      'criada_em': agoraSql(),
    });
    return saldo;
  }

  // --------------------------------------------------------------- produtos
  /// [ordem]: 'nome' ou 'codigo' (código em ordem numérica).
  Future<List<Produto>> produtos(
      {String busca = '', String? categoria, String ordem = 'nome'}) async {
    final db = await _db;
    final where = <String>[];
    final args = <Object?>[];
    final b = busca.trim();
    if (b.isNotEmpty) {
      where.add('(nome_produto LIKE ? OR codigo LIKE ?)');
      args.add('%$b%');
      args.add('%$b%');
    }
    if (categoria != null && categoria.isNotEmpty) {
      where.add('categoria = ?');
      args.add(categoria);
    }
    final r = await db.query(
      'produtos',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: ordem == 'codigo'
          ? 'CAST(codigo AS INTEGER) ASC, codigo ASC'
          : 'nome_produto COLLATE NOCASE',
    );
    return r.map(Produto.fromMap).toList();
  }

  Future<List<String>> categorias() async {
    final db = await _db;
    final r = await db.rawQuery('SELECT DISTINCT categoria FROM produtos ORDER BY categoria');
    return r.map((e) => e['categoria'] as String).toList();
  }

  /// Salva o produto. Mudança de quantidade passa pelo livro de movimentações
  /// (entrada_inicial no cadastro, ajuste_manual na edição).
  Future<void> salvarProduto(Produto p) async {
    final db = await _db;
    try {
      await db.transaction((txn) async {
        final campos = p.toMap()..remove('quantidade_estoque');
        if (p.id == null) {
          campos['quantidade_estoque'] = 0;
          final id = await txn.insert('produtos', campos);
          if (p.estoque > 0) {
            await _mover(txn, id, p.estoque, 'entrada_inicial', motivo: 'Cadastro do produto');
          }
        } else {
          final atual = _primeiroInt(await txn.rawQuery(
              'SELECT quantidade_estoque FROM produtos WHERE id_produto = ?', [p.id]));
          await txn.update('produtos', campos, where: 'id_produto = ?', whereArgs: [p.id]);
          final delta = p.estoque - atual;
          if (delta != 0) {
            await _mover(txn, p.id!, delta, 'ajuste_manual', motivo: 'Ajuste na edição do produto');
          }
        }
      });
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) {
        throw Exception('Já existe um produto com esse código.');
      }
      throw _erroBanco(e);
    }
  }

  /// Exclui o produto. Se ele já tem vendas ou movimentações, apenas o inativa
  /// (mantém o histórico). Retorna true se foi excluído de fato.
  Future<bool> excluirProduto(int id) async {
    final db = await _db;
    final usos = _primeiroInt(await db.rawQuery(
      'SELECT (SELECT COUNT(*) FROM itens_pedido WHERE id_produto = ?) '
      '+ (SELECT COUNT(*) FROM movimentacoes_estoque WHERE id_produto = ?)',
      [id, id],
    ));
    if (usos > 0) {
      await db.update('produtos', {'status': 'Inativo'}, where: 'id_produto = ?', whereArgs: [id]);
      return false;
    }
    await db.delete('produtos', where: 'id_produto = ?', whereArgs: [id]);
    return true;
  }

  // ---------------------------------------------------------------- clientes
  Future<List<Cliente>> clientes({String busca = ''}) async {
    final db = await _db;
    final b = busca.trim();
    final r = await db.query(
      'clientes',
      where: b.isEmpty
          ? 'ativo = 1 AND anonimizada_em IS NULL'
          : 'ativo = 1 AND anonimizada_em IS NULL AND (nome LIKE ? OR instagram_username LIKE ? OR telefone LIKE ?)',
      whereArgs: b.isEmpty ? null : ['%$b%', '%$b%', '%$b%'],
      orderBy: 'nome COLLATE NOCASE',
    );
    return r.map(Cliente.fromMap).toList();
  }

  Future<void> salvarCliente(Cliente c) async {
    final db = await _db;
    final user = _semArroba(c.instagram);
    if (c.nome.trim().isEmpty || user.isEmpty) {
      throw Exception('Nome e Instagram são obrigatórios.');
    }
    final m = c.toMap()..['instagram_username'] = user;
    try {
      if (c.id == null) {
        final ja = await db.query('clientes',
            where: 'LOWER(instagram_username) = ?', whereArgs: [user], limit: 1);
        if (ja.isNotEmpty) {
          final e = ja.first;
          if (e['anonimizada_em'] != null) {
            throw Exception('Este Instagram pertence a uma cliente anonimizada (LGPD).');
          }
          if (((e['ativo'] as num?)?.toInt() ?? 1) == 0) {
            // cadastrar de novo o Instagram de uma cliente inativa a reativa
            await db.update(
              'clientes',
              {'ativo': 1, 'nome': c.nome.trim(), 'telefone': c.telefone},
              where: 'id_cliente = ?',
              whereArgs: [e['id_cliente']],
            );
            return;
          }
          throw Exception('Já existe um cliente com esse Instagram.');
        }
        m['data_cadastro'] = agoraSql();
        await db.insert('clientes', m);
      } else {
        await db.update('clientes', m, where: 'id_cliente = ?', whereArgs: [c.id]);
      }
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) {
        throw Exception('Já existe um cliente com esse Instagram.');
      }
      throw _erroBanco(e);
    }
  }

  /// Cliente com pedidos é apenas inativada (RF04). Retorna true se foi removida de verdade.
  Future<bool> excluirCliente(int id) async {
    final db = await _db;
    final usos = _primeiroInt(
      await db.rawQuery('SELECT COUNT(*) FROM pedidos WHERE id_cliente = ?', [id]),
    );
    if (usos > 0) {
      await db.update('clientes', {'ativo': 0}, where: 'id_cliente = ?', whereArgs: [id]);
      return false;
    }
    await db.transaction((txn) async {
      await txn.update('conversas', {'id_cliente': null},
          where: 'id_cliente = ?', whereArgs: [id]);
      await txn.delete('clientes', where: 'id_cliente = ?', whereArgs: [id]);
    });
    return true;
  }

  // ----------------------------------------------------------------- pedidos
  static const String _selectPedido = '''
    SELECT ped.*, c.nome AS nome_cliente, c.instagram_username, c.telefone
    FROM pedidos ped JOIN clientes c ON c.id_cliente = ped.id_cliente
  ''';

  Future<List<Pedido>> pedidos({String? status}) async {
    final db = await _db;
    String where = '';
    List<Object?>? args;
    if (status == 'Estornado') {
      where = 'WHERE ped.estornado_em IS NOT NULL';
    } else if (status == 'Pago') {
      where = "WHERE ped.status_pedido = 'Pago' AND ped.estornado_em IS NULL";
    } else if (status != null) {
      where = 'WHERE ped.status_pedido = ?';
      args = [status];
    }
    final r = await db.rawQuery('$_selectPedido $where ORDER BY ped.id_pedido DESC', args);
    return r.map(Pedido.fromMap).toList();
  }

  /// Dados do estorno do pedido (null se não houve): valor, motivo, se voltou ao estoque.
  Future<Map<String, Object?>?> correcaoDoPedido(int idPedido) async {
    final db = await _db;
    final r = await db.query('correcoes_pedidos',
        where: 'id_pedido = ?', whereArgs: [idPedido], limit: 1);
    return r.isEmpty ? null : r.first;
  }

  Future<List<ItemPedido>> itensDoPedido(int idPedido) async {
    final db = await _db;
    final r = await db.rawQuery(
      '''SELECT p.nome_produto, i.quantidade, i.preco_unitario
         FROM itens_pedido i JOIN produtos p ON p.id_produto = i.id_produto
         WHERE i.id_pedido = ?''',
      [idPedido],
    );
    return r
        .map((m) => ItemPedido(
              nomeProduto: m['nome_produto'] as String,
              quantidade: (m['quantidade'] as num).toInt(),
              precoUnitario: (m['preco_unitario'] as num).toDouble(),
            ))
        .toList();
  }

  /// Cria o pedido validando o estoque (RF07) e dando baixa automática pelo livro
  /// de movimentações (tipo "venda"), tudo em uma única transação.
  Future<int> criarPedido({
    required int idCliente,
    required List<ItemCarrinho> itens,
    String? cep,
    double frete = 0,
  }) async {
    if (itens.isEmpty) throw Exception('Adicione ao menos um produto.');
    final db = await _db;
    try {
      return await db.transaction<int>((txn) async {
        final cli = await txn.query('clientes',
            columns: ['ativo', 'anonimizada_em'],
            where: 'id_cliente = ?',
            whereArgs: [idCliente],
            limit: 1);
        if (cli.isEmpty || cli.first['anonimizada_em'] != null || cli.first['ativo'] == 0) {
          throw Exception('Cliente inativa ou não encontrada.');
        }

        final precos = <double>[];
        var totalProdutos = 0.0;
        for (final it in itens) {
          if (it.quantidade <= 0) throw Exception('Quantidade inválida.');
          final r = await txn.query('produtos',
              where: 'id_produto = ?', whereArgs: [it.produtoId], limit: 1);
          if (r.isEmpty) throw Exception('Produto não encontrado.');
          if (r.first['status'] != 'Ativo') {
            throw Exception('O produto "${r.first['nome_produto']}" está inativo.');
          }
          final estoque = (r.first['quantidade_estoque'] as num).toInt();
          if (it.quantidade > estoque) {
            throw Exception('Estoque insuficiente para "${r.first['nome_produto']}".');
          }
          final preco = (r.first['preco'] as num).toDouble();
          precos.add(preco);
          totalProdutos += preco * it.quantidade;
        }

        final id = await txn.insert('pedidos', {
          'id_cliente': idCliente,
          'data_pedido': agoraSql(),
          'status_pedido': 'Pendente',
          'valor_total': totalProdutos + frete,
          'cep_entrega': cep,
          'frete': frete,
        });

        for (var i = 0; i < itens.length; i++) {
          await txn.insert('itens_pedido', {
            'id_pedido': id,
            'id_produto': itens[i].produtoId,
            'quantidade': itens[i].quantidade,
            'preco_unitario': precos[i],
          });
          await _mover(txn, itens[i].produtoId, -itens[i].quantidade, 'venda', idPedido: id);
        }
        return id;
      });
    } on DatabaseException catch (e) {
      throw _erroBanco(e);
    }
  }

  /// Pendente -> Pago. Forma de pagamento obrigatória (Pix, Transferência ou Boleto).
  Future<void> finalizarPedido(int id, String formaPagamento) async {
    if (!formasPagamento.contains(formaPagamento)) {
      throw Exception('Escolha uma forma de pagamento válida.');
    }
    final db = await _db;
    try {
      final n = await db.update(
        'pedidos',
        {'status_pedido': 'Pago', 'forma_pagamento': formaPagamento},
        where: 'id_pedido = ? AND status_pedido = ?',
        whereArgs: [id, 'Pendente'],
      );
      if (n != 1) throw Exception('Só pedido Pendente pode ser finalizado.');
    } on DatabaseException catch (e) {
      throw _erroBanco(e);
    }
  }

  /// Cancela um pedido PENDENTE e devolve os itens ao estoque (uma única vez).
  /// Pedido Pago não é cancelado: use [estornarPedido].
  Future<void> cancelarPedido(int id) async {
    final db = await _db;
    try {
      await db.transaction((txn) async {
        final atual = await txn.query('pedidos',
            columns: ['status_pedido'], where: 'id_pedido = ?', whereArgs: [id], limit: 1);
        if (atual.isEmpty) throw Exception('Pedido não encontrado.');
        if (atual.first['status_pedido'] != 'Pendente') {
          throw Exception('Só pedido Pendente pode ser cancelado. Pedido Pago deve ser estornado.');
        }
        final n = await txn.update(
          'pedidos',
          {'status_pedido': 'Cancelado', 'cancelado_em': agoraSql()},
          where: 'id_pedido = ? AND status_pedido = ?',
          whereArgs: [id, 'Pendente'],
        );
        if (n != 1) throw Exception('O pedido já foi alterado. Nada foi feito.');
        final itens = await txn.rawQuery(
          'SELECT id_produto, SUM(quantidade) AS quantidade FROM itens_pedido '
          'WHERE id_pedido = ? GROUP BY id_produto',
          [id],
        );
        for (final it in itens) {
          await _mover(txn, it['id_produto'] as int, (it['quantidade'] as num).toInt(),
              'estorno_cancelamento',
              idPedido: id);
        }
      });
    } on DatabaseException catch (e) {
      throw _erroBanco(e);
    }
  }

  /// Estorno de pedido PAGO (só a administradora). O pedido original não muda:
  /// grava-se uma linha em `correcoes_pedidos` e a data em `pedidos.estornado_em`.
  Future<void> estornarPedido(int id, {required String motivo, required bool devolverEstoque}) async {
    if (!Sessao.ehAdministradora) {
      throw Exception('Você não tem permissão para esta ação');
    }
    final m = motivo.trim();
    if (m.length < 5) throw Exception('Informe o motivo do estorno (mínimo 5 caracteres).');
    final db = await _db;
    try {
      await db.transaction((txn) async {
        final r = await txn.query('pedidos',
            columns: ['status_pedido', 'valor_total', 'frete'],
            where: 'id_pedido = ?',
            whereArgs: [id],
            limit: 1);
        if (r.isEmpty) throw Exception('Pedido não encontrado.');
        if (r.first['status_pedido'] != 'Pago') {
          throw Exception('Só pedido Pago pode ser estornado.');
        }
        final agora = agoraSql();
        final n = await txn.update(
          'pedidos',
          {'estornado_em': agora},
          where: "id_pedido = ? AND status_pedido = 'Pago' AND estornado_em IS NULL",
          whereArgs: [id],
        );
        if (n != 1) throw Exception('Este pedido já foi estornado. Nada foi alterado.');
        final valor = ((r.first['valor_total'] as num) - ((r.first['frete'] as num?) ?? 0)).toDouble();
        await txn.insert('correcoes_pedidos', {
          'id_pedido': id,
          'tipo': 'estorno',
          'motivo': m,
          'valor_estornado': double.parse(valor.toStringAsFixed(2)),
          'estoque_devolvido': devolverEstoque ? 1 : 0,
          'id_login': Sessao.usuario?.id,
          'criada_em': agora,
        });
        if (devolverEstoque) {
          final itens = await txn.rawQuery(
            'SELECT id_produto, SUM(quantidade) AS quantidade FROM itens_pedido '
            'WHERE id_pedido = ? GROUP BY id_produto',
            [id],
          );
          for (final it in itens) {
            await _mover(txn, it['id_produto'] as int, (it['quantidade'] as num).toInt(),
                'estorno_pedido_pago',
                motivo: m, idPedido: id);
          }
        }
      });
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) {
        throw Exception('Este pedido já foi estornado. Nada foi alterado.');
      }
      throw _erroBanco(e);
    }
  }

  // ------------------------------------------------------------ fornecedores
  Future<List<Fornecedor>> fornecedores() async {
    final db = await _db;
    final r = await db.query('fornecedores', orderBy: 'data_pedido DESC, id_fornecedor DESC');
    return r.map(Fornecedor.fromMap).toList();
  }

  Future<void> salvarFornecedor(Fornecedor f) async {
    final db = await _db;
    if (f.id == null) {
      await db.insert('fornecedores', f.toMap());
    } else {
      await db.update('fornecedores', f.toMap(), where: 'id_fornecedor = ?', whereArgs: [f.id]);
    }
  }

  Future<void> alterarStatusFornecedor(int id, String status) async {
    final db = await _db;
    await db.update('fornecedores', {'status_pagamento': status},
        where: 'id_fornecedor = ?', whereArgs: [id]);
  }

  Future<void> excluirFornecedor(int id) async {
    final db = await _db;
    await db.delete('fornecedores', where: 'id_fornecedor = ?', whereArgs: [id]);
  }

  // -------------------------------------------------------------- relatórios
  /// [inicio] inclusivo, [fim] exclusivo. Vendas não incluem o frete; estornos
  /// entram como valor negativo na data em que foram registrados.
  Future<Relatorio> relatorio(DateTime inicio, DateTime fim) async {
    final db = await _db;
    final a = agoraSql(inicio);
    final b = agoraSql(fim);
    final args = [a, b];

    final fat = (await db.rawQuery(
      '''SELECT COALESCE(SUM(valor_total - frete), 0) AS total, COUNT(*) AS qtde
         FROM pedidos WHERE status_pedido = 'Pago' AND data_pedido >= ? AND data_pedido < ?''',
      args,
    ))
        .first;

    final est = (await db.rawQuery(
      '''SELECT COALESCE(SUM(valor_estornado), 0) AS total, COUNT(*) AS qtde FROM correcoes_pedidos
         WHERE tipo = 'estorno' AND criada_em >= ? AND criada_em < ?''',
      args,
    ))
        .first;

    Future<List<MapEntry<String, int>>> ranking(String ordem) async {
      final r = await db.rawQuery(
        '''SELECT p.nome_produto AS nome, SUM(i.quantidade) AS total
           FROM itens_pedido i
           JOIN pedidos ped ON ped.id_pedido = i.id_pedido
           JOIN produtos p ON p.id_produto = i.id_produto
           WHERE ped.status_pedido = 'Pago' AND ped.data_pedido >= ? AND ped.data_pedido < ?
           GROUP BY p.id_produto ORDER BY total $ordem LIMIT 5''',
        args,
      );
      return r.map((m) => MapEntry(m['nome'] as String, (m['total'] as num).toInt())).toList();
    }

    final porDia = await db.rawQuery(
      '''SELECT DATE(data_pedido) AS dia, SUM(valor_total - frete) AS total
         FROM pedidos WHERE status_pedido = 'Pago' AND data_pedido >= ? AND data_pedido < ?
         GROUP BY DATE(data_pedido) ORDER BY dia ASC''',
      args,
    );

    final limiteBaixo = int.tryParse((await config('estoque_baixo')) ?? '') ?? estoqueBaixoLimite;
    final baixo = await db.query(
      'produtos',
      where: "quantidade_estoque <= ? AND status = 'Ativo'",
      whereArgs: [limiteBaixo],
      orderBy: 'quantidade_estoque ASC',
    );

    final hora = await db.rawQuery(
      '''SELECT strftime('%H', data_pedido) AS h, COUNT(*) AS q
         FROM pedidos WHERE status_pedido = 'Pago' AND data_pedido >= ? AND data_pedido < ?
         GROUP BY h ORDER BY q DESC LIMIT 1''',
      args,
    );

    final tamanhos = await db.rawQuery(
      '''SELECT p.tamanho AS tam, SUM(i.quantidade) AS total
         FROM itens_pedido i
         JOIN pedidos ped ON ped.id_pedido = i.id_pedido
         JOIN produtos p ON p.id_produto = i.id_produto
         WHERE ped.status_pedido = 'Pago' AND ped.data_pedido >= ? AND ped.data_pedido < ?
           AND p.tamanho IS NOT NULL AND p.tamanho <> ''
         GROUP BY p.tamanho ORDER BY total DESC LIMIT 3''',
      args,
    );

    final limite = agoraSql(DateTime.now().subtract(const Duration(days: 30)));
    final parados = await db.rawQuery(
      '''SELECT * FROM produtos p
         WHERE p.status = 'Ativo' AND p.quantidade_estoque > 0
           AND COALESCE((SELECT MAX(ped.data_pedido) FROM itens_pedido i
                         JOIN pedidos ped ON ped.id_pedido = i.id_pedido
                         WHERE i.id_produto = p.id_produto AND ped.status_pedido = 'Pago'), '0000') < ?
         ORDER BY p.quantidade_estoque DESC LIMIT 5''',
      [limite],
    );

    final vendas = (fat['total'] as num).toDouble();
    final estornos = (est['total'] as num).toDouble();
    return Relatorio(
      faturamento: vendas - estornos,
      vendas: vendas,
      estornos: estornos,
      qtdeEstornos: (est['qtde'] as num).toInt(),
      qtdePedidos: (fat['qtde'] as num).toInt(),
      maisVendidos: await ranking('DESC'),
      menosVendidos: await ranking('ASC'),
      vendasPorDia: porDia
          .map((m) => MapEntry(m['dia'] as String, (m['total'] as num).toDouble()))
          .toList(),
      estoqueBaixo: baixo.map(Produto.fromMap).toList(),
      horaPico: hora.isEmpty ? null : '${hora.first['h']}h',
      tamanhosMaisVendidos: tamanhos
          .map((m) => MapEntry(m['tam'] as String, (m['total'] as num).toInt()))
          .toList(),
      parados: parados.map(Produto.fromMap).toList(),
    );
  }

  // ------------------------------------------- Central de Mensagens (SIMULAÇÃO)
  Future<List<Conversa>> conversas() async {
    final db = await _db;
    final r = await db.rawQuery('''
      SELECT c.*, cli.nome AS cliente_nome,
        (SELECT texto FROM mensagens m WHERE m.id_conversa = c.id_conversa
          ORDER BY m.id_mensagem DESC LIMIT 1) AS ultima_mensagem,
        (SELECT direcao FROM mensagens m WHERE m.id_conversa = c.id_conversa
          ORDER BY m.id_mensagem DESC LIMIT 1) AS ultima_direcao
      FROM conversas c LEFT JOIN clientes cli ON cli.id_cliente = c.id_cliente
      WHERE c.anonimizada_em IS NULL
      ORDER BY c.atualizada_em DESC, c.id_conversa DESC''');
    return r.map(Conversa.fromMap).toList();
  }

  Future<Conversa?> conversaPorId(int id) async {
    final todas = await conversas();
    for (final c in todas) {
      if (c.id == id) return c;
    }
    return null;
  }

  static const String _msgDemo =
      'Conversa de demonstração não pode ser vinculada a cliente real.';

  /// Tira a conversa do modo demonstração (fictícia) para poder cadastrar/vincular cliente.
  Future<void> usarConversaDemoComoNormal(int idConversa) async {
    final db = await _db;
    await db.update('conversas', {'demo': 0}, where: 'id_conversa = ?', whereArgs: [idConversa]);
  }

  /// Liga a conversa a uma cliente ATIVA (ou desliga, com [idCliente] nulo).
  Future<void> vincularConversa(int idConversa, int? idCliente) async {
    final db = await _db;
    final c = await db.query('conversas',
        columns: ['demo'], where: 'id_conversa = ?', whereArgs: [idConversa], limit: 1);
    if (c.isEmpty) throw Exception('Conversa não encontrada.');
    if (c.first['demo'] == 1) throw Exception(_msgDemo);
    if (idCliente != null) {
      final cli = await db.query('clientes',
          columns: ['id_cliente'],
          where: 'id_cliente = ? AND ativo = 1 AND anonimizada_em IS NULL',
          whereArgs: [idCliente],
          limit: 1);
      if (cli.isEmpty) throw Exception('Cliente não encontrada ou inativa.');
    }
    try {
      await db.update('conversas', {'id_cliente': idCliente},
          where: 'id_conversa = ?', whereArgs: [idConversa]);
    } on DatabaseException catch (e) {
      throw _erroBanco(e);
    }
  }

  /// Cadastra uma cliente NOVA direto da conversa e já a vincula (uma transação).
  /// O @ é o da conversa. Se já existe cliente ATIVA com esse @, só vincula;
  /// se existe INATIVA, orienta a reativar em Clientes. Devolve a mensagem para a tela.
  Future<String> cadastrarClienteDaConversa(int idConversa,
      {required String nome, String? telefone}) async {
    final n = nome.trim();
    if (n.isEmpty) throw Exception('Informe o nome da cliente.');
    final db = await _db;
    try {
      return await db.transaction<String>((txn) async {
        final c = await txn.query('conversas',
            where: 'id_conversa = ?', whereArgs: [idConversa], limit: 1);
        if (c.isEmpty) throw Exception('Conversa não encontrada.');
        if (c.first['demo'] == 1) throw Exception(_msgDemo);
        if (c.first['id_cliente'] != null) {
          throw Exception('Esta conversa já está vinculada a uma cliente.');
        }
        final user = _semArroba(c.first['contato_usuario'] as String);
        final ja = await txn.query('clientes',
            where: 'LOWER(instagram_username) = ?', whereArgs: [user], limit: 1);
        if (ja.isNotEmpty) {
          final e = ja.first;
          if (e['anonimizada_em'] != null) {
            throw Exception('Este Instagram pertence a uma cliente anonimizada (LGPD).');
          }
          if (((e['ativo'] as num?)?.toInt() ?? 1) == 0) {
            throw Exception('Já existe uma cliente inativa com este Instagram (${e['nome']}). '
                'Cadastre-a de novo em Clientes para reativá-la e depois vincule à conversa.');
          }
          await txn.update('conversas', {'id_cliente': e['id_cliente']},
              where: 'id_conversa = ?', whereArgs: [idConversa]);
          return '${e['nome']} já estava cadastrada: a conversa foi vinculada a ela.';
        }
        final tel = (telefone ?? '').trim();
        final id = await txn.insert('clientes', {
          'nome': n,
          'instagram_username': user,
          'telefone': tel.isEmpty ? null : tel,
          'data_cadastro': agoraSql(),
        });
        await txn.update('conversas', {'id_cliente': id},
            where: 'id_conversa = ? AND id_cliente IS NULL', whereArgs: [idConversa]);
        return 'Cliente $n cadastrada e vinculada. Você já pode montar o pedido.';
      });
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) {
        throw Exception('Já existe um cliente com esse Instagram. Nada foi cadastrado.');
      }
      throw _erroBanco(e);
    }
  }

  Future<String> statusDaConversa(int idConversa) async {
    final db = await _db;
    final r = await db.query('conversas',
        columns: ['status'], where: 'id_conversa = ?', whereArgs: [idConversa], limit: 1);
    return r.isEmpty ? 'pendente' : r.first['status'] as String;
  }

  Future<List<Mensagem>> mensagensDa(int idConversa) async {
    final db = await _db;
    final r = await db.query('mensagens',
        where: 'id_conversa = ?', whereArgs: [idConversa], orderBy: 'id_mensagem ASC');
    return r.map(Mensagem.fromMap).toList();
  }

  String _textoMensagem(String texto) {
    final t = texto.trim();
    if (t.isEmpty) throw Exception('Escreva a mensagem.');
    if (t.length > 1000) throw Exception('A mensagem pode ter no máximo 1000 caracteres.');
    return t;
  }

  Future<void> _gravarMensagem(int idConversa, String direcao, String texto) async {
    final db = await _db;
    final t = _textoMensagem(texto);
    final agora = agoraSql();
    await db.transaction((txn) async {
      final c = await txn.query('conversas',
          columns: ['status'], where: 'id_conversa = ?', whereArgs: [idConversa], limit: 1);
      if (c.isEmpty) throw Exception('Conversa não encontrada.');
      final status = c.first['status'] as String;
      await txn.insert('mensagens', {
        'id_conversa': idConversa,
        'direcao': direcao,
        'texto': t,
        'canal': 'simulacao',
        'enviada_por': direcao == 'enviada' ? Sessao.usuario?.id : null,
        'criada_em': agora,
      });
      // recebida reabre conversa finalizada; enviada tira de "Pendente"
      final novo = direcao == 'recebida'
          ? (status == 'finalizada' ? 'pendente' : status)
          : (status == 'pendente' ? 'em_atendimento' : status);
      await txn.update('conversas', {'status': novo, 'atualizada_em': agora},
          where: 'id_conversa = ?', whereArgs: [idConversa]);
    });
  }

  /// Resposta da loja (simulada: grava só no banco, nada sai para o Instagram).
  Future<void> enviarMensagem(int idConversa, String texto) =>
      _gravarMensagem(idConversa, 'enviada', texto);

  /// Simula uma mensagem que a cliente mandaria.
  Future<void> receberMensagemSimulada(int idConversa, String texto) =>
      _gravarMensagem(idConversa, 'recebida', texto);

  Future<void> alterarStatusConversa(int idConversa, String status) async {
    if (!const ['pendente', 'em_atendimento', 'finalizada'].contains(status)) {
      throw Exception('Situação inválida.');
    }
    final db = await _db;
    await db.update('conversas', {'status': status, 'atualizada_em': agoraSql()},
        where: 'id_conversa = ?', whereArgs: [idConversa]);
  }

  /// Abre uma conversa simulada. Um mesmo @ nunca abre duas conversas: a mensagem
  /// entra na conversa existente. Devolve o id da conversa.
  Future<int> novaConversaSimulada({
    required String nome,
    required String usuario,
    required String primeiraMensagem,
  }) async {
    final u = _semArroba(usuario);
    if (u.isEmpty || nome.trim().isEmpty) throw Exception('Informe o nome e o @ do contato.');
    final texto = _textoMensagem(primeiraMensagem);
    final db = await _db;
    final ja = await db.query('conversas',
        columns: ['id_conversa'],
        where: 'LOWER(contato_usuario) = ? AND anonimizada_em IS NULL',
        whereArgs: [u],
        limit: 1);
    final agora = agoraSql();
    final id = ja.isNotEmpty
        ? ja.first['id_conversa'] as int
        : await db.insert('conversas', {
            'contato_nome': nome.trim(),
            'contato_usuario': u,
            'canal': 'simulacao',
            'status': 'pendente',
            'demo': 0,
            'criada_em': agora,
            'atualizada_em': agora,
          });
    await receberMensagemSimulada(id, texto);
    return id;
  }

  // ----------------------------------------------------------- configurações
  Future<String?> config(String chave) async {
    final db = await _db;
    final r = await db.query('configuracoes', where: 'chave = ?', whereArgs: [chave], limit: 1);
    return r.isEmpty ? null : r.first['valor'] as String?;
  }

  Future<void> definirConfig(String chave, String valor) async {
    final db = await _db;
    await db.insert('configuracoes', {'chave': chave, 'valor': valor},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<PixConfig> configPix() async => PixConfig(
        chave: (await config('pix_chave')) ?? '',
        nome: (await config('pix_nome')) ?? 'Lojinha da Vits',
        cidade: (await config('pix_cidade')) ?? 'Sao Caetano do Sul',
      );

  Future<void> salvarConfigPix(PixConfig c) async {
    await definirConfig('pix_chave', c.chave);
    await definirConfig('pix_nome', c.nome);
    await definirConfig('pix_cidade', c.cidade);
  }
}

final Repo repo = Repo();
