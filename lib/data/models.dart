/// Modelos do GrowMarket (mesmo modelo relacional do relatório PIM).

class Usuario {
  final int id;
  final String nome;
  final String email;
  final String perfil;
  const Usuario({required this.id, required this.nome, required this.email, required this.perfil});
}

class Produto {
  final int? id;
  final String nome;
  final String codigo;
  final String categoria;
  final String? tamanho;
  final double preco;
  final int estoque;
  final String status;
  final String? descricao;

  const Produto({
    this.id,
    required this.nome,
    required this.codigo,
    this.categoria = 'Vestuário',
    this.tamanho,
    required this.preco,
    required this.estoque,
    this.status = 'Ativo',
    this.descricao,
  });

  factory Produto.fromMap(Map<String, Object?> m) => Produto(
        id: m['id_produto'] as int?,
        nome: m['nome_produto'] as String,
        codigo: m['codigo'] as String,
        categoria: (m['categoria'] as String?) ?? 'Vestuário',
        tamanho: m['tamanho'] as String?,
        preco: (m['preco'] as num).toDouble(),
        estoque: (m['quantidade_estoque'] as num).toInt(),
        status: (m['status'] as String?) ?? 'Ativo',
        descricao: m['descricao'] as String?,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id_produto': id,
        'nome_produto': nome,
        'codigo': codigo,
        'categoria': categoria,
        'tamanho': tamanho,
        'preco': preco,
        'quantidade_estoque': estoque,
        'status': status,
        'descricao': descricao,
      };
}

class Cliente {
  final int? id;
  final String nome;
  final String instagram;
  final String? telefone;

  const Cliente({this.id, required this.nome, required this.instagram, this.telefone});

  factory Cliente.fromMap(Map<String, Object?> m) => Cliente(
        id: m['id_cliente'] as int?,
        nome: m['nome'] as String,
        instagram: m['instagram_username'] as String,
        telefone: m['telefone'] as String?,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id_cliente': id,
        'nome': nome,
        'instagram_username': instagram,
        'telefone': telefone,
      };
}

class Pedido {
  final int id;
  final int idCliente;
  final String data;
  final String status;
  final String? formaPagamento;
  final double total;
  final String? cep;
  final double frete;
  final String nomeCliente;
  final String instagram;
  final String? telefone;
  final String? estornadoEm;

  const Pedido({
    required this.id,
    required this.idCliente,
    required this.data,
    required this.status,
    this.formaPagamento,
    required this.total,
    this.cep,
    required this.frete,
    required this.nomeCliente,
    required this.instagram,
    this.telefone,
    this.estornadoEm,
  });

  bool get estornado => estornadoEm != null;

  /// Pago + estornado aparece como "Estornado" (não fica na lista de Pagos).
  String get statusExibicao => estornado ? 'Estornado' : status;

  factory Pedido.fromMap(Map<String, Object?> m) => Pedido(
        id: m['id_pedido'] as int,
        idCliente: m['id_cliente'] as int,
        data: (m['data_pedido'] as String?) ?? '',
        status: (m['status_pedido'] as String?) ?? 'Pendente',
        formaPagamento: m['forma_pagamento'] as String?,
        total: (m['valor_total'] as num).toDouble(),
        cep: m['cep_entrega'] as String?,
        frete: (m['frete'] as num?)?.toDouble() ?? 0,
        nomeCliente: (m['nome_cliente'] as String?) ?? '',
        instagram: (m['instagram_username'] as String?) ?? '',
        telefone: m['telefone'] as String?,
        estornadoEm: m['estornado_em'] as String?,
      );
}

class ItemPedido {
  final String nomeProduto;
  final int quantidade;
  final double precoUnitario;
  const ItemPedido({required this.nomeProduto, required this.quantidade, required this.precoUnitario});

  double get subtotal => quantidade * precoUnitario;
}

/// Item no carrinho de um novo pedido.
class ItemCarrinho {
  final int produtoId;
  final String nome;
  final double preco;
  final int estoque;
  int quantidade;
  ItemCarrinho({
    required this.produtoId,
    required this.nome,
    required this.preco,
    required this.estoque,
    this.quantidade = 1,
  });

  double get subtotal => quantidade * preco;
}

class Fornecedor {
  final int? id;
  final String nome;
  final String? contato;
  final double valor;
  final String data; // yyyy-MM-dd
  final String status;
  final String? observacoes;
  final String? cnpj;

  const Fornecedor({
    this.id,
    required this.nome,
    this.contato,
    required this.valor,
    required this.data,
    this.status = 'Pendente',
    this.observacoes,
    this.cnpj,
  });

  factory Fornecedor.fromMap(Map<String, Object?> m) => Fornecedor(
        id: m['id_fornecedor'] as int?,
        nome: m['nome'] as String,
        contato: m['contato'] as String?,
        valor: (m['valor'] as num).toDouble(),
        data: (m['data_pedido'] as String?) ?? '',
        status: (m['status_pagamento'] as String?) ?? 'Pendente',
        observacoes: m['observacoes'] as String?,
        cnpj: m['cnpj'] as String?,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id_fornecedor': id,
        'nome': nome,
        'contato': contato,
        'valor': valor,
        'data_pedido': data,
        'status_pagamento': status,
        'observacoes': observacoes,
        'cnpj': cnpj,
      };
}

class PixConfig {
  final String chave;
  final String nome;
  final String cidade;
  const PixConfig({required this.chave, required this.nome, required this.cidade});
}

/// Resultado da tela de Relatórios.
class Relatorio {
  /// Faturamento líquido = vendas pagas (sem frete) + estornos (negativos).
  final double faturamento;
  final double vendas;
  final double estornos; // soma dos estornos do período (valor positivo)
  final int qtdeEstornos;
  final int qtdePedidos;
  final List<MapEntry<String, int>> maisVendidos;
  final List<MapEntry<String, int>> menosVendidos;
  final List<MapEntry<String, double>> vendasPorDia;
  final List<Produto> estoqueBaixo;

  /// Insights pedidos pela lojista na entrevista (Apêndice C do PIM).
  final String? horaPico; // horário em que mais vende
  final List<MapEntry<String, int>> tamanhosMaisVendidos;
  final List<Produto> parados; // sem venda há 30+ dias -> sugerir desconto

  const Relatorio({
    required this.faturamento,
    required this.vendas,
    required this.estornos,
    required this.qtdeEstornos,
    required this.qtdePedidos,
    required this.maisVendidos,
    required this.menosVendidos,
    required this.vendasPorDia,
    required this.estoqueBaixo,
    required this.horaPico,
    required this.tamanhosMaisVendidos,
    required this.parados,
  });

  double get ticketMedio => qtdePedidos == 0 ? 0 : vendas / qtdePedidos;
}

/// Conversa da Central de Mensagens (MODO SIMULAÇÃO: nada é enviado ao Instagram).
class Conversa {
  final int id;
  final String contatoNome;
  final String contatoUsuario;
  final String status; // pendente | em_atendimento | finalizada
  final bool demo;
  final String atualizadaEm;
  final String? ultimaMensagem;
  final String? ultimaDirecao; // recebida | enviada
  final int? idCliente; // cliente cadastrada vinculada (null = sem cadastro)
  final String? clienteNome;

  const Conversa({
    required this.id,
    required this.contatoNome,
    required this.contatoUsuario,
    required this.status,
    required this.demo,
    required this.atualizadaEm,
    this.ultimaMensagem,
    this.ultimaDirecao,
    this.idCliente,
    this.clienteNome,
  });

  /// Nome mostrado nas telas: o da cliente vinculada; senão o do contato
  /// (sem o sufixo "(fictícia)" quando a conversa já saiu da demonstração).
  String get nomeExibicao {
    if (clienteNome != null && clienteNome!.isNotEmpty) return clienteNome!;
    return demo ? contatoNome : contatoNome.replaceAll(RegExp(r'\s*\(fict[ií]ci[oa]\)'), '');
  }

  /// Cliente escreveu por último e a conversa ainda não foi finalizada.
  bool get semResposta => status != 'finalizada' && ultimaDirecao == 'recebida';

  String get statusRotulo {
    switch (status) {
      case 'em_atendimento':
        return 'Em atendimento';
      case 'finalizada':
        return 'Finalizada';
      default:
        return 'Pendente';
    }
  }

  factory Conversa.fromMap(Map<String, Object?> m) => Conversa(
        id: m['id_conversa'] as int,
        contatoNome: (m['contato_nome'] as String?) ?? '',
        contatoUsuario: (m['contato_usuario'] as String?) ?? '',
        status: (m['status'] as String?) ?? 'pendente',
        demo: (m['demo'] as num?)?.toInt() == 1,
        atualizadaEm: (m['atualizada_em'] as String?) ?? '',
        ultimaMensagem: m['ultima_mensagem'] as String?,
        ultimaDirecao: m['ultima_direcao'] as String?,
        idCliente: m['id_cliente'] as int?,
        clienteNome: m['cliente_nome'] as String?,
      );
}

class Mensagem {
  final int id;
  final bool recebida;
  final String texto;
  final String criadaEm;
  const Mensagem({required this.id, required this.recebida, required this.texto, required this.criadaEm});

  factory Mensagem.fromMap(Map<String, Object?> m) => Mensagem(
        id: m['id_mensagem'] as int,
        recebida: m['direcao'] == 'recebida',
        texto: (m['texto'] as String?) ?? '',
        criadaEm: (m['criada_em'] as String?) ?? '',
      );
}
