import 'package:flutter/material.dart';

import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../services/cnpj_service.dart';
import 'widgets.dart';

class FornecedoresScreen extends StatefulWidget {
  const FornecedoresScreen({super.key});

  @override
  State<FornecedoresScreen> createState() => _FornecedoresScreenState();
}

class _FornecedoresScreenState extends State<FornecedoresScreen> {
  List<Fornecedor> _lista = [];
  bool _carregando = true;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    final l = await repo.fornecedores();
    if (!mounted) return;
    setState(() {
      _lista = l;
      _carregando = false;
    });
  }

  Future<void> _novo() async {
    final f = await showDialog<Fornecedor>(context: context, builder: (_) => const _FormFornecedor());
    if (f == null) return;
    try {
      await repo.salvarFornecedor(f);
      if (mounted) aviso(context, 'Compra registrada.');
      _carregar();
    } catch (e) {
      if (mounted) aviso(context, msgErro(e), erro: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalPendente =
        _lista.where((f) => f.status == 'Pendente').fold(0.0, (s, f) => s + f.valor);
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _novo,
        icon: const Icon(Icons.add),
        label: const Text('Nova compra'),
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
              children: [
                Wrap(children: [
                  Indicador(
                      titulo: 'A pagar (pendente)',
                      valor: moeda(totalPendente),
                      icone: Icons.pending_actions),
                ]),
                if (_lista.isEmpty) const Vazio('Nenhuma compra registrada.'),
                for (final f in _lista)
                  Card(
                    child: ListTile(
                      leading: const CircleAvatar(child: Icon(Icons.local_shipping_outlined)),
                      title: Text(f.nome),
                      isThreeLine: f.observacoes != null && f.observacoes!.isNotEmpty,
                      subtitle: Text(
                        '${dataBr(f.data)}'
                        '${f.contato != null ? ' · ${f.contato}' : ''}'
                        '${f.cnpj != null ? ' · CNPJ ${f.cnpj}' : ''}'
                        '${f.observacoes != null && f.observacoes!.isNotEmpty ? '\n${f.observacoes}' : ''}',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(moeda(f.valor), style: const TextStyle(fontWeight: FontWeight.bold)),
                          const SizedBox(width: 8),
                          ActionChip(
                            label: Text(f.status),
                            backgroundColor: f.status == 'Pago'
                                ? Colors.green.shade100
                                : Colors.orange.shade100,
                            onPressed: () async {
                              await repo.alterarStatusFornecedor(
                                  f.id!, f.status == 'Pago' ? 'Pendente' : 'Pago');
                              _carregar();
                            },
                          ),
                          IconButton(
                            tooltip: 'Excluir',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () async {
                              if (!await confirmar(context, 'Excluir "${f.nome}"?')) return;
                              await repo.excluirFornecedor(f.id!);
                              _carregar();
                            },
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

class _FormFornecedor extends StatefulWidget {
  const _FormFornecedor();

  @override
  State<_FormFornecedor> createState() => _FormFornecedorState();
}

class _FormFornecedorState extends State<_FormFornecedor> {
  final _cnpj = TextEditingController();
  final _nome = TextEditingController();
  final _contato = TextEditingController();
  final _valor = TextEditingController();
  final _obs = TextEditingController();
  DateTime _data = DateTime.now();
  String _status = 'Pendente';
  bool _buscando = false;
  String? _msg;

  @override
  void dispose() {
    for (final c in [_cnpj, _nome, _contato, _valor, _obs]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Preenche nome e contato a partir do CNPJ (BrasilAPI).
  Future<void> _buscarCnpj() async {
    setState(() {
      _buscando = true;
      _msg = null;
    });
    final e = await CnpjService.buscar(_cnpj.text);
    if (!mounted) return;
    setState(() {
      _buscando = false;
      if (e == null) {
        _msg = 'CNPJ não encontrado (confira os 14 números ou a internet).';
      } else {
        _nome.text = e.nomeExibicao;
        if (e.telefone != null) _contato.text = e.telefone!;
        _msg = 'Situação cadastral: ${e.situacao ?? '-'}'
            '${e.cidade != null ? ' · ${e.cidade}/${e.uf ?? ''}' : ''}';
      }
    });
  }

  Future<void> _escolherData() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _data,
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      locale: const Locale('pt', 'BR'),
    );
    if (d != null) setState(() => _data = d);
  }

  void _salvar() {
    final valor = lerNumero(_valor.text);
    if (_nome.text.trim().isEmpty || valor == null || valor < 0) {
      setState(() => _msg = 'Informe o fornecedor e um valor válido.');
      return;
    }
    Navigator.pop(
      context,
      Fornecedor(
        nome: _nome.text.trim(),
        contato: _contato.text.trim().isEmpty ? null : _contato.text.trim(),
        valor: valor,
        data: dataSql(_data),
        status: _status,
        observacoes: _obs.text.trim().isEmpty ? null : _obs.text.trim(),
        cnpj: soDigitos(_cnpj.text).length == 14 ? soDigitos(_cnpj.text) : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nova compra de mercadoria'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _cnpj,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'CNPJ (opcional, preenche sozinho)'),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton(
                  onPressed: _buscando ? null : _buscarCnpj,
                  child: _buscando
                      ? const SizedBox(
                          height: 14, width: 14, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('Buscar'),
                ),
              ]),
              const SizedBox(height: 10),
              TextField(controller: _nome, decoration: const InputDecoration(labelText: 'Fornecedor')),
              const SizedBox(height: 10),
              TextField(controller: _contato, decoration: const InputDecoration(labelText: 'Contato')),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _valor,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Valor (R\$)'),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: _escolherData,
                  icon: const Icon(Icons.calendar_today, size: 16),
                  label: Text(dataBr(dataSql(_data))),
                ),
              ]),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                // ignore: deprecated_member_use
                value: _status,
                decoration: const InputDecoration(labelText: 'Pagamento'),
                items: const [
                  DropdownMenuItem(value: 'Pendente', child: Text('Pendente')),
                  DropdownMenuItem(value: 'Pago', child: Text('Pago')),
                ],
                onChanged: (v) => setState(() => _status = v ?? 'Pendente'),
              ),
              const SizedBox(height: 10),
              TextField(controller: _obs, decoration: const InputDecoration(labelText: 'Descrição / observações')),
              if (_msg != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_msg!),
                ),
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
