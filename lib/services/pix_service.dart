/// Gera o "Pix Copia e Cola" (BR Code estático, padrão do Banco Central)
/// 100% em Dart, sem depender de nenhuma API externa.
class PixService {
  static String _campo(String id, String valor) =>
      '$id${valor.length.toString().padLeft(2, '0')}$valor';

  static const String _de = 'ÁÀÂÃÄáàâãäÉÈÊËéèêëÍÌÎÏíìîïÓÒÔÕÖóòôõöÚÙÛÜúùûüÇç';
  static const String _para = 'AAAAAaaaaaEEEEeeeeIIIIiiiiOOOOOoooooUUUUuuuuCc';

  static String _semAcentos(String s) {
    var r = s;
    for (var i = 0; i < _de.length; i++) {
      r = r.replaceAll(_de[i], _para[i]);
    }
    return r;
  }

  static String _limpa(String s, int max) {
    final t = _semAcentos(s).toUpperCase().replaceAll(RegExp(r'[^A-Z0-9 ]'), '').trim();
    return t.length > max ? t.substring(0, max) : t;
  }

  /// CRC16-CCITT (polinômio 0x1021, valor inicial 0xFFFF), exigido pelo BR Code.
  static String crc16(String texto) {
    var crc = 0xFFFF;
    for (final unidade in texto.codeUnits) {
      crc ^= (unidade << 8);
      for (var i = 0; i < 8; i++) {
        if ((crc & 0x8000) != 0) {
          crc = ((crc << 1) ^ 0x1021) & 0xFFFF;
        } else {
          crc = (crc << 1) & 0xFFFF;
        }
      }
    }
    return crc.toRadixString(16).toUpperCase().padLeft(4, '0');
  }

  /// [chave]: e-mail, telefone (+55...), CPF/CNPJ ou chave aleatória.
  static String gerar({
    required String chave,
    required String nome,
    required String cidade,
    double? valor,
    String txid = '***',
  }) {
    final conta = _campo('26', _campo('00', 'br.gov.bcb.pix') + _campo('01', chave.trim()));
    final id = txid == '***' ? '***' : txid.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    final sb = StringBuffer()
      ..write(_campo('00', '01'))
      ..write(_campo('01', '11'))
      ..write(conta)
      ..write(_campo('52', '0000'))
      ..write(_campo('53', '986'));
    if (valor != null && valor > 0) {
      sb.write(_campo('54', valor.toStringAsFixed(2)));
    }
    sb
      ..write(_campo('58', 'BR'))
      ..write(_campo('59', _limpa(nome, 25)))
      ..write(_campo('60', _limpa(cidade, 15)))
      ..write(_campo('62', _campo('05', id.length > 25 ? id.substring(0, 25) : id)))
      ..write('6304');
    final base = sb.toString();
    return base + crc16(base);
  }
}
