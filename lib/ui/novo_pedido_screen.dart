import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../services/cep_service.dart';
import '../services/feriados_service.dart';
import '../services/frete_service.dart';
import 'widgets.dart';

/// Tela de pedido: carrinho + frete por CEP (ViaCEP/BrasilAPI + feriados).
class NovoPedidoScreen extends StatefulWidget {
  /// Cliente já escolhida (ex.: vindo de uma conversa da Central de Mensagens).
  final int? clienteInicial;
  const NovoPedidoScreen({super.key, this.clienteInicial});

  @override
  State<NovoPedidoScreen> createState() => _NovoPedidoScreenState();
}

class _NovoPedidoScreenState extends State<NovoPedidoScreen> {
  List<Cliente> _clientes = [];
  List<Produto> _produtos = [];
  int? _clienteId;
  int? _produtoId;
  final _qtd = TextEditingController(text: '1');
  final _cep = TextEditingController();
  final List<ItemCarrinho> _carrinho = [];

  Frete? _frete;
  Endereco? _endereco;
  DateTime? _entrega;
  bool _buscandoCep = false;
  bool _salvando = false;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _qtd.dispose();
    _cep.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    final c = await repo.clientes();
    final p = (await repo.produtos()).where((x) => x.status == 'Ativo' && x.estoque > 0).toList();
    if (!mounted) return;
    setState(() {
      _clientes = c;
      _produtos = p;
      if (_clienteId == null && c.any((x) => x.id == widget.clienteInicial)) {
        _clienteId = widget.clienteInicial;
      }
    });
  }

  double get _totalProdutos => _carrinho.fold(0.0, (soma, i) => soma + i.subtotal);
  double get _valorFrete => _frete?.valor ?? 0;

  void _adicionar() {
    final id = _produtoId;
    final q = int.tryParse(_qtd.text.trim()) ?? 0;
    if (id == null || q <= 0) {
      aviso(context, 'Escolha um produto e uma quantidade válida.', erro: true);
      return;
    }
    final p = _produtos.firstWhere((x) => x.id == id);
    final existente = _carrinho.indexWhere((i) => i.produtoId == id);
    final jaNoCarrinho = existente >= 0 ? _carrinho[existente].quantidade : 0;
    if (jaNoCarrinho + q > p.estoque) {
      aviso(context, 'Estoque insuficiente para "${p.nome}" (disponível: ${p.estoque}).', erro: true);
      return;
    }
    setState(() {
      if (existente >= 0) {
        _carrinho[existente].quantidade += q;
      } else {
        _carrinho.add(ItemCarrinho(
            produtoId: id, nome: p.nome, preco: p.preco, estoque: p.estoque, quantidade: q));
      }
      _produtoId = null;
      _qtd.text = '1';
    });
  }

  Future<void> _calcularFrete() async {
    final f = FreteService.estimar(_cep.text);
    if (f == null) {
      aviso(context, 'CEP inválido. Digite os 8 números.', erro: true);
      return;
    }
    setState(() {
      _buscandoCep = true;
      _frete = f;
      _endereco = null;
      _entrega = null;
    });
    // As duas consultas de API rodam juntas: endereço (ViaCEP) e prazo real (feriados).
    final resultados = await Future.wait<Object?>([
      CepService.buscar(f.cep),
      FeriadosService.somarDiasUteis(DateTime.now(), f.prazoDias),
    ]);
    if (!mounted) return;
    setState(() {
      _endereco = resultados[0] as Endereco?;
      _entrega = resultados[1] as DateTime?;
      _buscandoCep = false;
    });
  }

  Future<void> _salvar() async {
    if (_clienteId == null) {
      aviso(context, 'Selecione o cliente.', erro: true);
      return;
    }
    setState(() => _salvando = true);
    try {
      await repo.criarPedido(
        idCliente: _clienteId!,
        itens: _carrinho,
        cep: _frete?.cep,
        frete: _valorFrete,
      );
      if (!mounted) return;
      aviso(context, 'Pedido registrado. Estoque atualizado.');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        aviso(context, msgErro(e), erro: true);
        setState(() => _salvando = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Novo pedido')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DropdownButtonFormField<int>(
            // ignore: deprecated_member_use
            value: _clienteId,
            decoration: const InputDecoration(labelText: 'Cliente'),
            items: [
              for (final c in _clientes)
                DropdownMenuItem(value: c.id, child: Text('${c.nome} (@${c.instagram})')),
            ],
            onChanged: (v) => setState(() => _clienteId = v),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: DropdownButtonFormField<int>(
                  // ignore: deprecated_member_use
                  value: _produtoId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Produto'),
                  items: [
                    for (final p in _produtos)
                      DropdownMenuItem(
                        value: p.id,
                        child: Text(
                            '${p.nome}${p.tamanho != null && p.tamanho!.isNotEmpty ? ' (${p.tamanho})' : ''}'
                            ' · ${moeda(p.preco)} · ${p.estoque} un.'),
                      ),
                  ],
                  onChanged: (v) => setState(() => _produtoId = v),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 80,
                child: TextField(
                  controller: _qtd,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Qtd'),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: _adicionar,
                icon: const Icon(Icons.add),
                label: const Text('Adicionar'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Secao(
            titulo: 'Itens do pedido',
            filho: _carrinho.isEmpty
                ? const Text('Nenhum item adicionado.')
                : Column(
                    children: [
                      for (var i = 0; i < _carrinho.length; i++)
                        ListTile(
                          dense: true,
                          title: Text('${_carrinho[i].quantidade}x ${_carrinho[i].nome}'),
                          subtitle: Text(moeda(_carrinho[i].preco)),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(moeda(_carrinho[i].subtotal)),
                              IconButton(
                                icon: const Icon(Icons.close),
                                onPressed: () => setState(() => _carrinho.removeAt(i)),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
          Secao(
            titulo: 'Frete e prazo de entrega',
            filho: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _cep,
                        keyboardType: TextInputType.number,
                        onSubmitted: (_) => _calcularFrete(),
                        decoration: const InputDecoration(labelText: 'CEP de entrega'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton.icon(
                      onPressed: _buscandoCep ? null : _calcularFrete,
                      icon: const Icon(Icons.local_shipping_outlined),
                      label: const Text('Calcular frete'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_buscandoCep) const LinearProgressIndicator(),
                if (_frete != null && !_buscandoCep) ...[
                  Text('Região: ${_frete!.regiao}'),
                  if (_endereco != null)
                    Text('Endereço: ${_endereco!.resumo} (via ${_endereco!.fonte})')
                  else
                    const Text('Endereço não encontrado (confira o CEP ou a internet).'),
                  Text('Frete estimado: ${moeda(_frete!.valor)}'),
                  Text('Prazo: ${_frete!.prazoDias} dias úteis'
                      '${_entrega != null ? ' · chega por volta de ${DateFormat("dd/MM (EEEE)", "pt_BR").format(_entrega!)}' : ''}'),
                ],
              ],
            ),
          ),
          const SizedBox(height: 6),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  Row(children: [
                    const Expanded(child: Text('Produtos')),
                    Text(moeda(_totalProdutos))
                  ]),
                  Row(children: [const Expanded(child: Text('Frete')), Text(moeda(_valorFrete))]),
                  const Divider(),
                  Row(children: [
                    const Expanded(
                        child: Text('Total',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
                    Text(moeda(_totalProdutos + _valorFrete),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  ]),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: (_salvando || _carrinho.isEmpty) ? null : _salvar,
            icon: const Icon(Icons.check),
            label: const Text('Registrar pedido'),
          ),
        ],
      ),
    );
  }
}
