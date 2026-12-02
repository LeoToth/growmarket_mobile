import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/format.dart';

class Endereco {
  final String cep;
  final String rua;
  final String bairro;
  final String cidade;
  final String uf;
  final String fonte;
  const Endereco({
    required this.cep,
    required this.rua,
    required this.bairro,
    required this.cidade,
    required this.uf,
    required this.fonte,
  });

  String get resumo {
    final partes = <String>[
      if (rua.isNotEmpty) rua,
      if (bairro.isNotEmpty) bairro,
      '$cidade/$uf',
    ];
    return partes.join(' - ');
  }
}

/// API 1 e 2: ViaCEP (principal) e BrasilAPI CEP v2 (reserva). Sem chave.
class CepService {
  static const _tempo = Duration(seconds: 6);

  /// Busca o endereço pelo CEP. Retorna null se o CEP não existir
  /// ou se nenhuma das duas APIs responder.
  static Future<Endereco?> buscar(String cep) async {
    final c = soDigitos(cep);
    if (c.length != 8) return null;
    return await _viaCep(c) ?? await _brasilApi(c);
  }

  static Future<Endereco?> _viaCep(String c) async {
    try {
      final r = await http.get(Uri.parse('https://viacep.com.br/ws/$c/json/')).timeout(_tempo);
      if (r.statusCode != 200) return null;
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      if (j['erro'] != null) return null;
      return Endereco(
        cep: c,
        rua: (j['logradouro'] ?? '') as String,
        bairro: (j['bairro'] ?? '') as String,
        cidade: (j['localidade'] ?? '') as String,
        uf: (j['uf'] ?? '') as String,
        fonte: 'ViaCEP',
      );
    } catch (_) {
      return null;
    }
  }

  static Future<Endereco?> _brasilApi(String c) async {
    try {
      final r = await http.get(Uri.parse('https://brasilapi.com.br/api/cep/v2/$c')).timeout(_tempo);
      if (r.statusCode != 200) return null;
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      return Endereco(
        cep: c,
        rua: (j['street'] ?? '') as String,
        bairro: (j['neighborhood'] ?? '') as String,
        cidade: (j['city'] ?? '') as String,
        uf: (j['state'] ?? '') as String,
        fonte: 'BrasilAPI',
      );
    } catch (_) {
      return null;
    }
  }
}
