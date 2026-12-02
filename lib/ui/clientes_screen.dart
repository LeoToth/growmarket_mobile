import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../services/contato_service.dart';
import 'widgets.dart';

class ClientesScreen extends StatefulWidget {
  const ClientesScreen({super.key});

  @override
  State<ClientesScreen> createState() => _ClientesScreenState();
}

class _ClientesScreenState extends State<ClientesScreen> {
  final _busca = TextEditingController();
  List<Cliente> _lista = [];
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
    final l = await repo.clientes(busca: _busca.text);
    if (!mounted) return;
    setState(() {
      _lista = l;
      _carregando = false;
    });
  }

  Future<void> _editar([Cliente? original]) async {
    final nome = TextEditingController(text: original?.nome ?? '');
    final insta = TextEditingController(text: original?.instagram ?? '');
    final tel = TextEditingController(text: original?.telefone ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(original == null ? 'Novo cliente' : 'Editar cliente'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nome, decoration: const InputDecoration(labelText: 'Nome')),
              const SizedBox(height: 10),
              TextField(
                  controller: insta,
                  decoration: const InputDecoration(labelText: 'Instagram', prefixText: '@')),
              const SizedBox(height: 10),
              TextField(
                  controller: tel,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Telefone / WhatsApp')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Salvar')),
        ],
      ),
    );
    if (ok != true) return;
    final instagram = insta.text.trim().replaceAll('@', '');
    if (nome.text.trim().isEmpty || instagram.isEmpty) {
      if (mounted) aviso(context, 'Nome e Instagram são obrigatórios.', erro: true);
      return;
    }
    try {
      await repo.salvarCliente(Cliente(
        id: original?.id,
        nome: nome.text.trim(),
        instagram: instagram,
        telefone: tel.text.trim().isEmpty ? null : tel.text.trim(),
      ));
      if (mounted) aviso(context, 'Cliente salvo.');
      _carregar();
    } catch (e) {
      if (mounted) aviso(context, msgErro(e), erro: true);
    }
  }

  Future<void> _excluir(Cliente c) async {
    if (!await confirmar(context, 'Excluir "${c.nome}"? Se houver pedidos, ela será apenas inativada.')) return;
    try {
      final removido = await repo.excluirCliente(c.id!);
      if (mounted) {
        aviso(context,
            removido ? 'Cliente excluída.' : 'Cliente tem pedidos: foi inativada (o histórico fica).');
      }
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
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Novo cliente'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _busca,
              onChanged: (_) => _carregar(),
              decoration: const InputDecoration(
                labelText: 'Buscar por nome ou Instagram',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          Expanded(
            child: _carregando
                ? const Center(child: CircularProgressIndicator())
                : _lista.isEmpty
                    ? const Vazio('Nenhum cliente encontrado.')
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 90),
                        itemCount: _lista.length,
                        itemBuilder: (context, i) {
                          final c = _lista[i];
                          return Card(
                            child: ListTile(
                              leading: const CircleAvatar(child: Icon(Icons.person)),
                              title: Text(c.nome),
                              subtitle: Text('@${c.instagram}'
                                  '${c.telefone != null ? ' · ${c.telefone}' : ''}'),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: 'Abrir conversa no Instagram',
                                    icon: const Icon(Icons.camera_alt_outlined),
                                    onPressed: () => ContatoService.abrirInstagramDm(c.instagram),
                                  ),
                                  if (c.telefone != null)
                                    IconButton(
                                      tooltip: 'Chamar no WhatsApp',
                                      icon: const Icon(Icons.chat_outlined),
                                      onPressed: () => ContatoService.abrirWhatsApp(c.telefone!),
                                    ),
                                  IconButton(
                                      tooltip: 'Editar',
                                      icon: const Icon(Icons.edit_outlined),
                                      onPressed: () => _editar(c)),
                                  IconButton(
                                      tooltip: 'Excluir',
                                      icon: const Icon(Icons.delete_outline),
                                      onPressed: () => _excluir(c)),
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
