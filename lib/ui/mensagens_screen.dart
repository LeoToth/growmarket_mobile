import 'package:flutter/material.dart';

import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../services/contato_service.dart';
import 'novo_pedido_screen.dart';
import 'widgets.dart';

/// Central de Mensagens (RF12) em MODO SIMULAÇÃO: as conversas ficam só no SQLite.
/// Nada é enviado ao Instagram nem recebido de lá. O botão "Abrir no Instagram"
/// apenas abre a DM da cliente no aplicativo do Instagram (link ig.me).
class MensagensScreen extends StatefulWidget {
  const MensagensScreen({super.key});

  @override
  State<MensagensScreen> createState() => _MensagensScreenState();
}

class _MensagensScreenState extends State<MensagensScreen> {
  List<Conversa> _lista = [];
  bool _carregando = true;
  bool _soSemResposta = false;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    final l = await repo.conversas();
    if (!mounted) return;
    setState(() {
      _lista = l;
      _carregando = false;
    });
  }

  Future<void> _abrir(Conversa c) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ConversaScreen(conversa: c)),
    );
    _carregar();
  }

  Future<void> _nova() async {
    final nome = TextEditingController();
    final usuario = TextEditingController();
    final texto = TextEditingController();
    String? erro;
    final id = await showDialog<int>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) => AlertDialog(
          title: const Text('Nova conversa simulada'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nome, decoration: const InputDecoration(labelText: 'Nome do contato')),
                const SizedBox(height: 10),
                TextField(
                    controller: usuario,
                    decoration: const InputDecoration(labelText: 'Instagram', prefixText: '@')),
                const SizedBox(height: 10),
                TextField(
                    controller: texto,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'Primeira mensagem recebida')),
                if (erro != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(erro!, style: TextStyle(color: Theme.of(c).colorScheme.error)),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () async {
                try {
                  final id = await repo.novaConversaSimulada(
                      nome: nome.text, usuario: usuario.text, primeiraMensagem: texto.text);
                  if (c.mounted) Navigator.pop(c, id);
                } catch (e) {
                  setD(() => erro = msgErro(e));
                }
              },
              child: const Text('Criar'),
            ),
          ],
        ),
      ),
    );
    nome.dispose();
    usuario.dispose();
    texto.dispose();
    if (id != null) _carregar();
  }

  Color _cor(Conversa c) {
    switch (c.status) {
      case 'finalizada':
        return Colors.green.shade700;
      case 'em_atendimento':
        return Colors.blue.shade700;
      default:
        return Colors.orange.shade800;
    }
  }

  @override
  Widget build(BuildContext context) {
    final semResposta = _lista.where((c) => c.semResposta).length;
    final lista = _soSemResposta ? _lista.where((c) => c.semResposta).toList() : _lista;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _nova,
        icon: const Icon(Icons.add_comment_outlined),
        label: const Text('Nova conversa'),
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: Colors.amber.shade100,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: const Text(
              'Modo simulação: as mensagens ficam só neste aplicativo e nada é enviado ao Instagram.',
              style: TextStyle(fontSize: 12),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Todas'),
                    selected: !_soSemResposta,
                    onSelected: (_) => setState(() => _soSemResposta = false),
                  ),
                  ChoiceChip(
                    label: Text('Sem resposta ($semResposta)'),
                    selected: _soSemResposta,
                    onSelected: (_) => setState(() => _soSemResposta = true),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: _carregando
                ? const Center(child: CircularProgressIndicator())
                : lista.isEmpty
                    ? const Vazio('Nenhuma conversa.')
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 90),
                        itemCount: lista.length,
                        itemBuilder: (context, i) {
                          final c = lista[i];
                          return Card(
                            child: ListTile(
                              onTap: () => _abrir(c),
                              leading: CircleAvatar(
                                backgroundColor: _cor(c).withOpacity(0.15),
                                child: Icon(Icons.chat_bubble_outline, color: _cor(c)),
                              ),
                              title: Text(c.nomeExibicao),
                              subtitle: Text(
                                '@${c.contatoUsuario} · ${c.statusRotulo}'
                                '${c.demo ? ' · demonstração' : ''}\n${c.ultimaMensagem ?? ''}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              isThreeLine: true,
                              trailing: c.semResposta
                                  ? Chip(
                                      label: const Text('Sem resposta'),
                                      backgroundColor: Colors.red.shade100,
                                      visualDensity: VisualDensity.compact,
                                    )
                                  : null,
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

class ConversaScreen extends StatefulWidget {
  final Conversa conversa;
  const ConversaScreen({super.key, required this.conversa});

  @override
  State<ConversaScreen> createState() => _ConversaScreenState();
}

class _ConversaScreenState extends State<ConversaScreen> {
  final _texto = TextEditingController();
  List<Mensagem> _msgs = [];
  late String _status;
  late Conversa _conv;
  bool _carregando = true;

  @override
  void initState() {
    super.initState();
    _conv = widget.conversa;
    _status = widget.conversa.status;
    _carregar();
  }

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    final m = await repo.mensagensDa(widget.conversa.id);
    final st = await repo.statusDaConversa(widget.conversa.id);
    final atual = await repo.conversaPorId(widget.conversa.id);
    if (!mounted) return;
    setState(() {
      if (atual != null) _conv = atual;
      _msgs = m;
      _status = st;
      _carregando = false;
    });
  }

  Future<void> _gravar(Future<void> Function(int id, String texto) acao) async {
    try {
      await acao(widget.conversa.id, _texto.text);
      _texto.clear();
      await _carregar();
    } catch (e) {
      if (mounted) aviso(context, msgErro(e), erro: true);
    }
  }

  Future<void> _cadastrar() async {
    final nome = TextEditingController(text: _conv.nomeExibicao);
    final tel = TextEditingController();
    String? erro;
    final msg = await showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) => AlertDialog(
          title: const Text('Cadastrar cliente'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Instagram: @${_conv.contatoUsuario} (o da própria conversa)'),
                const SizedBox(height: 10),
                TextField(controller: nome, decoration: const InputDecoration(labelText: 'Nome')),
                const SizedBox(height: 10),
                TextField(
                    controller: tel,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'Telefone (opcional)')),
                if (erro != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(erro!, style: TextStyle(color: Theme.of(c).colorScheme.error)),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () async {
                try {
                  final m = await repo.cadastrarClienteDaConversa(_conv.id,
                      nome: nome.text, telefone: tel.text);
                  if (c.mounted) Navigator.pop(c, m);
                } catch (e) {
                  setD(() => erro = msgErro(e));
                }
              },
              child: const Text('Cadastrar e vincular'),
            ),
          ],
        ),
      ),
    );
    nome.dispose();
    tel.dispose();
    if (msg != null) {
      if (mounted) aviso(context, msg);
      await _carregar();
    }
  }

  Future<void> _vincular() async {
    final lista = await repo.clientes();
    if (!mounted) return;
    final escolhida = await showDialog<Cliente>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('Vincular a qual cliente?'),
        children: [
          if (lista.isEmpty)
            const Padding(padding: EdgeInsets.all(16), child: Text('Nenhuma cliente cadastrada.')),
          for (final cli in lista)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, cli),
              child: Text('${cli.nome} (@${cli.instagram})'),
            ),
        ],
      ),
    );
    if (escolhida == null) return;
    try {
      await repo.vincularConversa(_conv.id, escolhida.id);
      if (mounted) aviso(context, 'Conversa vinculada à cliente.');
      await _carregar();
    } catch (e) {
      if (mounted) aviso(context, msgErro(e), erro: true);
    }
  }

  Future<void> _tirarDaDemo() async {
    if (!await confirmar(context,
        'Tirar esta conversa da demonstração? Depois dá para cadastrar cliente e montar pedido por ela.')) {
      return;
    }
    await repo.usarConversaDemoComoNormal(_conv.id);
    await _carregar();
  }

  Future<void> _desvincular() async {
    try {
      await repo.vincularConversa(_conv.id, null);
      await _carregar();
    } catch (e) {
      if (mounted) aviso(context, msgErro(e), erro: true);
    }
  }

  Future<void> _montarPedido() async {
    final criado = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => NovoPedidoScreen(clienteInicial: _conv.idCliente)),
    );
    if (criado == true && mounted) aviso(context, 'Pedido criado. Veja em Pedidos.');
  }

  Widget _painelCliente() {
    final c = _conv;
    if (c.demo) {
      return Container(
        width: double.infinity,
        color: Colors.grey.shade200,
        padding: const EdgeInsets.all(10),
        child: Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('Conversa de demonstração (fictícia): não aceita cliente.',
                style: TextStyle(fontSize: 12)),
            OutlinedButton(
              onPressed: _tirarDaDemo,
              child: const Text('Usar como conversa normal'),
            ),
          ],
        ),
      );
    }
    if (c.idCliente != null) {
      return Container(
        width: double.infinity,
        color: Colors.green.shade50,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('Cliente: ${c.clienteNome ?? ''}',
                style: const TextStyle(fontWeight: FontWeight.w600)),
            FilledButton.icon(
              onPressed: _montarPedido,
              icon: const Icon(Icons.shopping_bag_outlined, size: 18),
              label: const Text('Montar pedido'),
            ),
            TextButton(onPressed: _desvincular, child: const Text('Desvincular')),
          ],
        ),
      );
    }
    return Container(
      width: double.infinity,
      color: Colors.orange.shade50,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Wrap(
        spacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Text('Sem cadastro', style: TextStyle(fontWeight: FontWeight.w600)),
          FilledButton.icon(
            onPressed: _cadastrar,
            icon: const Icon(Icons.person_add_alt, size: 18),
            label: const Text('Cadastrar cliente'),
          ),
          OutlinedButton(onPressed: _vincular, child: const Text('Vincular a existente')),
        ],
      ),
    );
  }

  Future<void> _mudarStatus(String s) async {
    await repo.alterarStatusConversa(widget.conversa.id, s);
    if (mounted) setState(() => _status = s);
  }

  @override
  Widget build(BuildContext context) {
    final c = _conv;
    return Scaffold(
      appBar: AppBar(
        title: Text(c.nomeExibicao),
        actions: [
          IconButton(
            tooltip: 'Abrir no Instagram',
            icon: const Icon(Icons.open_in_new),
            onPressed: () async {
              final ok = await ContatoService.abrirInstagramDm(c.contatoUsuario);
              if (!ok && context.mounted) aviso(context, 'Não foi possível abrir o Instagram.', erro: true);
            },
          ),
          PopupMenuButton<String>(
            tooltip: 'Situação',
            onSelected: _mudarStatus,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'pendente', child: Text('Pendente')),
              PopupMenuItem(value: 'em_atendimento', child: Text('Em atendimento')),
              PopupMenuItem(value: 'finalizada', child: Text('Finalizada')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: Colors.amber.shade100,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text('@${c.contatoUsuario} · situação: $_status · simulação',
                style: const TextStyle(fontSize: 12)),
          ),
          _painelCliente(),
          Expanded(
            child: _carregando
                ? const Center(child: CircularProgressIndicator())
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _msgs.length,
                    itemBuilder: (context, i) {
                      final m = _msgs[i];
                      return Align(
                        alignment: m.recebida ? Alignment.centerLeft : Alignment.centerRight,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          padding: const EdgeInsets.all(10),
                          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
                          decoration: BoxDecoration(
                            color: m.recebida
                                ? Colors.grey.shade200
                                : Theme.of(context).colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(m.texto),
                              const SizedBox(height: 2),
                              Text(dataHoraBr(m.criadaEm),
                                  style: Theme.of(context).textTheme.bodySmall),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _texto,
                      minLines: 1,
                      maxLines: 3,
                      decoration: const InputDecoration(hintText: 'Escreva a mensagem'),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Simular mensagem da cliente',
                    icon: const Icon(Icons.person_outline),
                    onPressed: () => _gravar(repo.receberMensagemSimulada),
                  ),
                  IconButton.filled(
                    tooltip: 'Enviar resposta (simulada)',
                    icon: const Icon(Icons.send),
                    onPressed: () => _gravar(repo.enviarMensagem),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
