import 'package:url_launcher/url_launcher.dart';

import '../core/format.dart';

/// Abre Instagram Direct e WhatsApp do cliente (links profundos, sem API/chave).
class ContatoService {
  static Future<bool> abrirInstagramDm(String usuario) {
    final u = usuario.replaceAll('@', '').trim();
    return launchUrl(Uri.parse('https://ig.me/m/$u'), mode: LaunchMode.externalApplication);
  }

  static Future<bool> abrirWhatsApp(String telefone, {String mensagem = ''}) {
    var d = soDigitos(telefone);
    if (d.length <= 11) d = '55$d';
    final texto = mensagem.isEmpty ? '' : '?text=${Uri.encodeComponent(mensagem)}';
    return launchUrl(Uri.parse('https://wa.me/$d$texto'), mode: LaunchMode.externalApplication);
  }
}
