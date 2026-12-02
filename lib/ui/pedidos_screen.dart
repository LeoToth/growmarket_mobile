import 'package:flutter/material.dart';

import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../services/contato_service.dart';
import 'novo_pedido_screen.dart';
import 'pix_dialog.dart';
import 'widgets.dart';

class PedidosScreen extends StatefulWidget {
  const PedidosScreen({super.key});

  @override
  State<PedidosScreen> createState() => _PedidosScreenState();
}

class _PedidosScreenState extends State<PedidosScreen> {
  String? _status; // null = todos
  List<Pedido> _lista = [];
  bool _carregando = true;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    final l = await repo.pedidos(status: _status);
    if (!mounted) return;
    setState(() {
      _lista = l;
      _carregando = false;
    });
  }

  Future<void> _novo() async {
    final criado = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const NovoPedidoScreen()),
    );
    if (criado == true) _carregar();
  }

  Color _corStatus(String s) {
    switch (s) {
      case 'Pago':
        return Colors.green.shade700;
      case 'Estornado':
        return Colors.purple.shade700;
      case 'Cancelado':
        return Colors.red.shade700;
      default:
        return Colors.orange.shade800;
    }
  }

  /// Estorno de pedido Pago (só administradora): motivo + devolver ao estoque ou não.
  Future<bool> _estornar(BuildContext ctx, Pedido p) async {
    final motivo = TextEditingController();
    var devolver = true;
    String? erro;
    final ok = await showDialog<bool>(
      context: ctx,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) => AlertDialog(
          title: Text('Cancelar pedido #${p.id} (estorno)'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Devolver à cliente: ${moeda(p.total)} '
                  '(produtos ${moeda(p.total - p.frete)} + frete ${moeda(p.frete)}).\n'
                  'No relatório entram só os produtos (${moeda(p.total - p.frete)}), porque o frete '
                  'não é receita da loja. O pedido pago continua registrado; o estorno entra como '
                  'valor negativo no dia de hoje.'),
              const SizedBox(height: 10),
              TextField(
                controller: motivo,
                decoration: const InputDecoration(labelText: 'Motivo do estorno'),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: devolver,
                onChanged: (v) => setD(() => devolver = v ?? true),
                title: const Text('A mercadoria voltou ao estoque'),
              ),
              if (erro != null)
                Text(erro!, style: TextStyle(color: Theme.of(c).colorScheme.error)),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Voltar')),
            FilledButton(
              onPressed: () async {
                try {
                  await repo.estornarPedido(p.id,
                      motivo: motivo.text, devolverEstoque: devolver);
                  if (c.mounted) Navigator.pop(c, true);
                } catch (e) {
                  setD(() => erro = msgErro(e));
                }
              },
              child: const Text('Confirmar estorno'),
            ),
          ],
        ),
      ),
    );
    motivo.dispose();
    return ok ?? false;
  }

  Future<void> _detalhe(Pedido p) async {
    final itens = await repo.itensDoPedido(p.id);
    final correcao = p.estornado ? await repo.correcaoDoPedido(p.id) : null;
    if (!mounted) return;
    String forma = 'Pix';
    await showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) => AlertDialog(
          title: Text('Pedido #${p.id} · ${p.statusExibicao}'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Cliente: ${p.nomeCliente} (@${p.instagram})'),
                  Text('Data: ${dataHoraBr(p.data)}'),
                  if (p.formaPagamento != null) Text('Pagamento: ${p.formaPagamento}'),
                  if (p.cep != null && p.cep!.isNotEmpty) Text('CEP de entrega: ${p.cep}'),
                  const Divider(),
                  for (final it in itens)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          Expanded(child: Text('${it.quantidade}x ${it.nomeProduto}')),
                          Text(moeda(it.subtotal)),
                        ],
                      ),
                    ),
                  const Divider(),
                  Row(children: [
                    const Expanded(child: Text('Produtos')),
                    Text(moeda(p.total - p.frete)),
                  ]),
                  Row(children: [const Expanded(child: Text('Frete')), Text(moeda(p.frete))]),
                  Row(children: [
                    const Expanded(
                        child: Text('Total', style: TextStyle(fontWeight: FontWeight.bold))),
                    Text(moeda(p.total), style: const TextStyle(fontWeight: FontWeight.bold)),
                  ]),
                  if (p.estornado) ...[
                    const Divider(),
                    Text('Estornado em ${dataHoraBr(p.estornadoEm)}',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, color: Colors.purple.shade700)),
                    if (correcao != null) ...[
                      Text('Devolvido à cliente: ${moeda(p.total)} (produtos + frete)'),
                      Text('No relatório (sem frete): '
                          '${moeda((correcao['valor_estornado'] as num).toDouble())}'),
                      Text('Motivo: ${correcao['motivo']}'),
                      Text(correcao['estoque_devolvido'] == 1
                          ? 'Mercadoria voltou ao estoque.'
                          : 'Mercadoria não voltou ao estoque.'),
                    ],
                  ],
                  if (p.status == 'Pendente') ...[
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      // ignore: deprecated_member_use
                      value: forma,
                      decoration: const InputDecoration(labelText: 'Forma de pagamento'),
                      items: [
                        for (final f in formasPagamento) DropdownMenuItem(value: f, child: Text(f)),
                      ],
                      onChanged: (v) => setD(() => forma = v ?? 'Pix'),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            if (p.telefone != null && p.telefone!.isNotEmpty)
              TextButton(
                onPressed: () => ContatoService.abrirWhatsApp(
                  p.telefone!,
                  mensagem:
                      'Olá, ${p.nomeCliente}! Seu pedido #${p.id} na Lojinha da Vits ficou em ${moeda(p.total)}.',
                ),
                child: const Text('WhatsApp'),
              ),
            if (p.status == 'Pendente')
              TextButton(
                onPressed: () => mostrarPix(c, p),
                child: const Text('Pix QR Code'),
              ),
            if (p.status == 'Pendente')
              TextButton(
                onPressed: () async {
                  if (!await confirmar(c, 'Cancelar o pedido e devolver os itens ao estoque?')) {
                    return;
                  }
                  try {
                    await repo.cancelarPedido(p.id);
                    if (c.mounted) Navigator.pop(c);
                    _carregar();
                  } catch (e) {
                    if (c.mounted) aviso(c, msgErro(e), erro: true);
                  }
                },
                child: const Text('Cancelar pedido'),
              ),
            if (p.status == 'Pago' && !p.estornado && Sessao.ehAdministradora)
              TextButton(
                onPressed: () async {
                  final ok = await _estornar(c, p);
                  if (ok && c.mounted) Navigator.pop(c);
                  if (ok) _carregar();
                },
                child: const Text('Cancelar (estornar)'),
              ),
            if (p.status == 'Pendente')
              FilledButton(
                onPressed: () async {
                  try {
                    await repo.finalizarPedido(p.id, forma);
                    if (c.mounted) Navigator.pop(c);
                    _carregar();
                  } catch (e) {
                    if (c.mounted) aviso(c, msgErro(e), erro: true);
                  }
                },
                child: const Text('Finalizar venda'),
              ),
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Fechar')),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _novo,
        icon: const Icon(Icons.add_shopping_cart),
        label: const Text('Novo pedido'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 8,
                children: [
                  for (final s in <String?>[null, 'Pendente', 'Pago', 'Estornado', 'Cancelado'])
                    ChoiceChip(
                      label: Text(s ?? 'Todos'),
                      selected: _status == s,
                      onSelected: (_) {
                        _status = s;
                        _carregar();
                      },
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: _carregando
                ? const Center(child: CircularProgressIndicator())
                : _lista.isEmpty
                    ? const Vazio('Nenhum pedido encontrado.')
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 90),
                        itemCount: _lista.length,
                        itemBuilder: (context, i) {
                          final p = _lista[i];
                          return Card(
                            child: ListTile(
                              onTap: () => _detalhe(p),
                              leading: CircleAvatar(
                                backgroundColor: _corStatus(p.statusExibicao).withOpacity(0.15),
                                child: Text('#${p.id}',
                                    style: TextStyle(fontSize: 11, color: _corStatus(p.statusExibicao))),
                              ),
                              title: Text(p.nomeCliente),
                              subtitle: Text('${dataHoraBr(p.data)} · ${p.statusExibicao}'),
                              trailing: Text(moeda(p.total),
                                  style: const TextStyle(fontWeight: FontWeight.bold)),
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
