import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/format.dart';

class Feriado {
  final DateTime data;
  final String nome;
  const Feriado(this.data, this.nome);
}

/// API 4: BrasilAPI Feriados Nacionais. Sem chave.
/// Usada para calcular prazo de entrega em DIAS ÚTEIS de verdade
/// e para mostrar o próximo feriado (oportunidade de campanha).
class FeriadosService {
  static final Map<int, List<Feriado>> _cache = {};

  static Future<List<Feriado>> doAno(int ano) async {
    final guardado = _cache[ano];
    if (guardado != null) return guardado;
    try {
      final r = await http
          .get(Uri.parse('https://brasilapi.com.br/api/feriados/v1/$ano'))
          .timeout(const Duration(seconds: 6));
      if (r.statusCode == 200) {
        final lista = jsonDecode(r.body) as List<dynamic>;
        final feriados = lista.map((e) {
          final m = e as Map<String, dynamic>;
          return Feriado(DateTime.parse(m['date'] as String), m['name'] as String);
        }).toList();
        _cache[ano] = feriados;
        return feriados;
      }
    } catch (_) {
      // sem internet: segue só com fins de semana
    }
    return <Feriado>[];
  }

  /// Próximo feriado nacional a partir de hoje (null se a API não responder).
  static Future<Feriado?> proximo() async {
    final hoje = DateTime.now();
    final h0 = DateTime(hoje.year, hoje.month, hoje.day);
    final todos = [...await doAno(hoje.year), ...await doAno(hoje.year + 1)];
    final futuros = todos.where((f) => !f.data.isBefore(h0)).toList()
      ..sort((a, b) => a.data.compareTo(b.data));
    return futuros.isEmpty ? null : futuros.first;
  }

  /// Data estimada de entrega somando [dias] dias úteis a [inicio],
  /// pulando sábados, domingos e feriados nacionais.
  static Future<DateTime> somarDiasUteis(DateTime inicio, int dias) async {
    final feriados = <String>{};
    for (final ano in {inicio.year, inicio.year + 1}) {
      for (final f in await doAno(ano)) {
        feriados.add(dataSql(f.data));
      }
    }
    var d = DateTime(inicio.year, inicio.month, inicio.day);
    var restam = dias;
    while (restam > 0) {
      d = d.add(const Duration(days: 1));
      final fimDeSemana = d.weekday == DateTime.saturday || d.weekday == DateTime.sunday;
      if (!fimDeSemana && !feriados.contains(dataSql(d))) restam--;
    }
    return d;
  }
}
