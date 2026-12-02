import 'package:flutter/material.dart';

void aviso(BuildContext context, String texto, {bool erro = false}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(texto),
      backgroundColor: erro ? Colors.red.shade700 : null,
    ),
  );
}

/// Remove o prefixo "Exception: " das mensagens para mostrar ao usuário.
String msgErro(Object e) => e.toString().replaceFirst('Exception: ', '');

Future<bool> confirmar(BuildContext context, String texto) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      content: Text(texto),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Confirmar')),
      ],
    ),
  );
  return r ?? false;
}

/// Cartão de indicador (faturamento, ticket médio...).
class Indicador extends StatelessWidget {
  final String titulo;
  final String valor;
  final IconData icone;
  const Indicador({super.key, required this.titulo, required this.valor, required this.icone});

  @override
  Widget build(BuildContext context) {
    final cor = Theme.of(context).colorScheme.primary;
    return SizedBox(
      width: 220,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(icone, color: cor, size: 30),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(titulo, style: Theme.of(context).textTheme.bodySmall),
                    Text(valor,
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class Secao extends StatelessWidget {
  final String titulo;
  final Widget filho;
  const Secao({super.key, required this.titulo, required this.filho});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titulo, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            filho,
          ],
        ),
      ),
    );
  }
}

/// Texto de lista vazia.
class Vazio extends StatelessWidget {
  final String texto;
  const Vazio(this.texto, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(24),
        child: Center(child: Text(texto, style: Theme.of(context).textTheme.bodyMedium)),
      );
}
