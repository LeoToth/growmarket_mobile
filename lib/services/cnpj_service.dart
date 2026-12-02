import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/format.dart';

class EmpresaCnpj {
  final String cnpj;
  final String razaoSocial;
  final String? nomeFantasia;
  final String? telefone;
  final String? email;
  final String? cidade;
  final String? uf;
  final String? situacao;
  const EmpresaCnpj({
    required this.cnpj,
    required this.razaoSocial,
    this.nomeFantasia,
    this.telefone,
    this.email,
    this.cidade,
    this.uf,
    this.situacao,
  });

  String get nomeExibicao =>
      (nomeFantasia != null && nomeFantasia!.trim().isNotEmpty) ? nomeFantasia! : razaoSocial;
}

/// API 3: BrasilAPI CNPJ (dados públicos da Receita). Sem chave.
class CnpjService {
  /// Retorna null se o CNPJ for inválido/inexistente ou a API estiver fora do ar.
  static Future<EmpresaCnpj?> buscar(String cnpj) async {
    final c = soDigitos(cnpj);
    if (c.length != 14) return null;
    try {
      final r = await http
          .get(Uri.parse('https://brasilapi.com.br/api/cnpj/v1/$c'))
          .timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return null;
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      String? texto(String chave) {
        final v = j[chave];
        if (v == null) return null;
        final s = v.toString().trim();
        return s.isEmpty ? null : s;
      }

      return EmpresaCnpj(
        cnpj: c,
        razaoSocial: texto('razao_social') ?? '',
        nomeFantasia: texto('nome_fantasia'),
        telefone: texto('ddd_telefone_1'),
        email: texto('email'),
        cidade: texto('municipio'),
        uf: texto('uf'),
        situacao: texto('descricao_situacao_cadastral'),
      );
    } catch (_) {
      return null;
    }
  }
}
