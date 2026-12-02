import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../services/pix_service.dart';
import 'widgets.dart';

/// Tela de configuração da chave Pix da loja. Retorna true se salvou.
Future<bool> configurarPix(BuildContext context) async {
  final atual = await repo.configPix();
  if (!context.mounted) return false;
  final chave = TextEditingController(text: atual.chave);
  final nome = TextEditingController(text: atual.nome);
  final cidade = TextEditingController(text: atual.cidade);

  final salvou = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Chave Pix da loja'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: chave,
              decoration: const InputDecoration(
                labelText: 'Chave Pix (e-mail, telefone, CPF/CNPJ ou aleatória)',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: nome,
              decoration: const InputDecoration(labelText: 'Nome do recebedor (até 25 letras)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: cidade,
              decoration: const InputDecoration(labelText: 'Cidade (até 15 letras)'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Salvar')),
      ],
    ),
  );

  if (salvou != true) return false;
  if (chave.text.trim().isEmpty) return false;
  await repo.salvarConfigPix(
    PixConfig(chave: chave.text.trim(), nome: nome.text.trim(), cidade: cidade.text.trim()),
  );
  return true;
}

/// Mostra o QR Code e o "copia e cola" do Pix para o pedido.
Future<void> mostrarPix(BuildContext context, Pedido pedido) async {
  var cfg = await repo.configPix();
  if (cfg.chave.isEmpty) {
    if (!context.mounted) return;
    final ok = await configurarPix(context);
    if (!ok || !context.mounted) return;
    cfg = await repo.configPix();
  }
  final payload = PixService.gerar(
    chave: cfg.chave,
    nome: cfg.nome,
    cidade: cfg.cidade,
    valor: pedido.total,
    txid: 'GM${pedido.id}',
  );
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('Pix · Pedido #${pedido.id}'),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(moeda(pedido.total), style: Theme.of(c).textTheme.headlineSmall),
            const SizedBox(height: 10),
            Container(
              color: Colors.white,
              padding: const EdgeInsets.all(8),
              child: QrImageView(data: payload, size: 240),
            ),
            const SizedBox(height: 10),
            SelectableText(payload, style: const TextStyle(fontSize: 11)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: payload));
            if (c.mounted) aviso(c, 'Pix copia e cola copiado.');
          },
          child: const Text('Copiar código'),
        ),
        FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Fechar')),
      ],
    ),
  );
}
