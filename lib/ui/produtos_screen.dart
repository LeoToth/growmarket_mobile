import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import 'widgets.dart';

class ProdutosScreen extends StatefulWidget {
  const ProdutosScreen({super.key});

  @override
  State<ProdutosScreen> createState() => _ProdutosScreenState();
}

class _ProdutosScreenState extends State<ProdutosScreen> {
  final _busca = TextEditingController();
  String? _categoria;
  String _ordem = 'nome';
  List<Produto> _lista = [];
  List<String> _categorias = [];
  bool _carregando = true;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    final lista = await repo.produtos(busca: _busca.text, categoria: _categoria, ordem: _ordem);
    final cats = await repo.categorias();
    if (!mounted) return;
    setState(() {
      _lista = lista;
      _categorias = cats;
      _carregando = false;
    });
  }

  Future<void> _editar([Produto? original]) async {
    final salvo = await showDialog<Produto>(
      context: context,
      builder: (_) => _FormProduto(original: original),
    );
    if (salvo == null) return;
    try {
      await repo.salvarProduto(salvo);
      if (mounted) aviso(context, 'Produto salvo.');
      _carregar();
    } catch (e) {
      if (mounted) aviso(context, msgErro(e), erro: true);
    }
  }

  Future<void> _excluir(Produto p) async {
    if (!await confirmar(context, 'Excluir "${p.nome}"?')) return;
    try {
      final excluido = await repo.excluirProduto(p.id!);
      if (!mounted) return;
      aviso(context, excluido ? 'Produto excluído.' : 'Produto já vendido: foi apenas inativado.');
      _carregar();
    } catch (e) {
      if (mounted) aviso(context, msgErro(e), erro: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editar(),
        icon: const Icon(Icons.add),
        label: const Text('Novo produto'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _busca,
                    onChanged: (_) => _carregar(),
                    decoration: const InputDecoration(
                      labelText: 'Buscar por nome ou código',
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 190,
                  child: DropdownButtonFormField<String?>(
                    // ignore: deprecated_member_use
                    value: _categoria,
                    decoration: const InputDecoration(labelText: 'Categoria'),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('Todas')),
                      for (final c in _categorias) DropdownMenuItem<String?>(value: c, child: Text(c)),
                    ],
                    onChanged: (v) {
                      _categoria = v;
                      _carregar();
                    },
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('Ordenar por:'),
                  ChoiceChip(
                    label: const Text('Nome'),
                    selected: _ordem == 'nome',
                    onSelected: (_) {
                      _ordem = 'nome';
                      _carregar();
                    },
                  ),
                  ChoiceChip(
                    label: const Text('Código'),
                    selected: _ordem == 'codigo',
                    onSelected: (_) {
                      _ordem = 'codigo';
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
                    ? const Vazio('Nenhum produto encontrado.')
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 90),
                        itemCount: _lista.length,
                        itemBuilder: (context, i) {
                          final p = _lista[i];
                          final baixo = p.estoque <= estoqueBaixoLimite;
                          return Card(
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: baixo ? Colors.orange.shade100 : null,
                                child: Icon(baixo ? Icons.warning_amber_rounded : Icons.checkroom),
                              ),
                              title: Text('${p.nome}${p.tamanho != null && p.tamanho!.isNotEmpty ? ' (${p.tamanho})' : ''}'),
                              isThreeLine: p.descricao != null && p.descricao!.isNotEmpty,
                              subtitle: Text(
                                'Cód. ${p.codigo} · ${p.categoria} · ${p.estoque} un.${p.status != 'Ativo' ? ' · ${p.status}' : ''}'
                                '${p.descricao != null && p.descricao!.isNotEmpty ? '\n${p.descricao}' : ''}',
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(moeda(p.preco),
                                      style: const TextStyle(fontWeight: FontWeight.bold)),
                                  IconButton(
                                      tooltip: 'Editar',
                                      icon: const Icon(Icons.edit_outlined),
                                      onPressed: () => _editar(p)),
                                  IconButton(
                                      tooltip: 'Excluir',
                                      icon: const Icon(Icons.delete_outline),
                                      onPressed: () => _excluir(p)),
                                ],
                              ),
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

class _FormProduto extends StatefulWidget {
  final Produto? original;
  const _FormProduto({this.original});

  @override
  State<_FormProduto> createState() => _FormProdutoState();
}

class _FormProdutoState extends State<_FormProduto> {
  late final TextEditingController _nome;
  late final TextEditingController _codigo;
  late final TextEditingController _categoria;
  late final TextEditingController _tamanho;
  late final TextEditingController _preco;
  late final TextEditingController _estoque;
  late final TextEditingController _descricao;
  String _status = 'Ativo';
  String? _erro;

  @override
  void initState() {
    super.initState();
    final o = widget.original;
    _nome = TextEditingController(text: o?.nome ?? '');
    _codigo = TextEditingController(text: o?.codigo ?? '');
    _categoria = TextEditingController(text: o?.categoria ?? 'Vestuário');
    _tamanho = TextEditingController(text: o?.tamanho ?? '');
    _preco = TextEditingController(text: o == null ? '' : o.preco.toStringAsFixed(2));
    _estoque = TextEditingController(text: o == null ? '' : '${o.estoque}');
    _descricao = TextEditingController(text: o?.descricao ?? '');
    _status = o?.status ?? 'Ativo';
  }

  @override
  void dispose() {
    for (final c in [_nome, _codigo, _categoria, _tamanho, _preco, _estoque, _descricao]) {
      c.dispose();
    }
    super.dispose();
  }

  void _salvar() {
    final preco = lerNumero(_preco.text);
    final estoque = int.tryParse(_estoque.text.trim());
    if (_nome.text.trim().isEmpty || _codigo.text.trim().isEmpty) {
      setState(() => _erro = 'Nome e código são obrigatórios.');
      return;
    }
    if (preco == null || preco <= 0 || estoque == null || estoque < 0) {
      setState(() => _erro = 'Informe um preço maior que zero e um estoque válido (0 ou mais).');
      return;
    }
    Navigator.pop(
      context,
      Produto(
        id: widget.original?.id,
        nome: _nome.text.trim(),
        codigo: _codigo.text.trim(),
        categoria: _categoria.text.trim().isEmpty ? 'Vestuário' : _categoria.text.trim(),
        tamanho: _tamanho.text.trim().isEmpty ? null : _tamanho.text.trim(),
        preco: preco,
        estoque: estoque,
        status: _status,
        descricao: _descricao.text.trim().isEmpty ? null : _descricao.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.original == null ? 'Novo produto' : 'Editar produto'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: _nome, decoration: const InputDecoration(labelText: 'Produto')),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                    child: TextField(
                        controller: _codigo,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: const InputDecoration(labelText: 'Código (só números)'))),
                const SizedBox(width: 10),
                Expanded(
                    child: TextField(
                        controller: _tamanho,
                        decoration: const InputDecoration(labelText: 'Tamanho (P, M, G...)'))),
              ]),
              const SizedBox(height: 10),
              TextField(
                  controller: _categoria, decoration: const InputDecoration(labelText: 'Categoria')),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                    child: TextField(
                        controller: _preco,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Preço (R\$)'))),
                const SizedBox(width: 10),
                Expanded(
                    child: TextField(
                        controller: _estoque,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Quantidade em estoque'))),
              ]),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                // ignore: deprecated_member_use
                value: _status,
                decoration: const InputDecoration(labelText: 'Status'),
                items: const [
                  DropdownMenuItem(value: 'Ativo', child: Text('Ativo')),
                  DropdownMenuItem(value: 'Inativo', child: Text('Inativo')),
                ],
                onChanged: (v) => setState(() => _status = v ?? 'Ativo'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _descricao,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Descrição'),
              ),
              if (_erro != null)
                Text(_erro!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(onPressed: _salvar, child: const Text('Salvar')),
      ],
    );
  }
}
