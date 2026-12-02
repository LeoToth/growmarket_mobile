import '../core/format.dart';

class Frete {
  final String cep;
  final double valor;
  final int prazoDias; // dias úteis
  final String regiao;
  const Frete({required this.cep, required this.valor, required this.prazoDias, required this.regiao});
}

/// Estimativa de frete por faixa de CEP (mesma tabela do sistema web do PIM).
/// Não é consulta em tempo real aos Correios (a loja não tem contrato empresarial).
/// O prazo em dias úteis é convertido em data real por FeriadosService.
class FreteService {
  // Origem: São Caetano do Sul/SP (prefixo de CEP 09).
  static const int _origemPrefixo = 9;

  // início, fim (prefixo de 2 dígitos), valor, prazo (dias úteis), região
  static const List<List<Object>> _faixas = [
    [0, 9, 12.90, 2, 'Grande São Paulo'],
    [10, 19, 18.90, 3, 'Interior de São Paulo'],
    [20, 28, 27.90, 5, 'Rio de Janeiro'],
    [29, 29, 29.90, 6, 'Espírito Santo'],
    [30, 39, 26.90, 5, 'Minas Gerais'],
    [40, 65, 36.90, 8, 'Nordeste'],
    [66, 69, 46.90, 11, 'Norte'],
    [70, 76, 33.90, 7, 'Centro-Oeste / DF'],
    [77, 77, 39.90, 9, 'Tocantins'],
    [78, 78, 42.90, 10, 'Mato Grosso (norte)'],
    [80, 87, 27.90, 5, 'Paraná / Santa Catarina'],
    [88, 89, 28.90, 5, 'Santa Catarina'],
    [90, 99, 30.90, 6, 'Rio Grande do Sul'],
  ];

  /// Retorna null se o CEP não tiver 8 dígitos.
  static Frete? estimar(String cep) {
    final c = soDigitos(cep);
    if (c.length != 8) return null;
    final prefixo = int.parse(c.substring(0, 2));
    for (final f in _faixas) {
      if ((f[0] as int) <= prefixo && prefixo <= (f[1] as int)) {
        var regiao = f[4] as String;
        if (prefixo == _origemPrefixo) regiao = 'São Caetano do Sul e região (local)';
        return Frete(
          cep: c,
          valor: (f[2] as num).toDouble(),
          prazoDias: f[3] as int,
          regiao: regiao,
        );
      }
    }
    return Frete(cep: c, valor: 39.90, prazoDias: 8, regiao: 'Outra região');
  }
}
