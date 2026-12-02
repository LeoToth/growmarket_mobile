import 'package:intl/intl.dart';

final NumberFormat _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');

/// Formata um valor em reais: 1234.5 -> "R$ 1.234,50".
String moeda(num valor) => _moeda.format(valor);

/// Converte "12,50" ou "12.50" em double. Retorna null se inválido.
double? lerNumero(String texto) {
  final t = texto.trim().replaceAll('R\$', '').replaceAll(' ', '').replaceAll(',', '.');
  return double.tryParse(t);
}

/// Mantém só os dígitos de um texto (CEP, CNPJ, telefone).
String soDigitos(String texto) => texto.replaceAll(RegExp(r'\D'), '');

/// "2026-11-18 14:30:00" -> "18/11/2026 14:30"
String dataHoraBr(String? valor) {
  if (valor == null || valor.isEmpty) return '-';
  final d = DateTime.tryParse(valor);
  if (d == null) return valor;
  return DateFormat('dd/MM/yyyy HH:mm', 'pt_BR').format(d);
}

/// "2026-11-18" -> "18/11/2026"
String dataBr(String? valor) {
  if (valor == null || valor.isEmpty) return '-';
  final d = DateTime.tryParse(valor);
  if (d == null) return valor;
  return DateFormat('dd/MM/yyyy', 'pt_BR').format(d);
}

/// Data/hora no formato guardado no banco (horário local).
String agoraSql([DateTime? d]) => DateFormat('yyyy-MM-dd HH:mm:ss').format(d ?? DateTime.now());

/// Somente a data, no formato do banco.
String dataSql(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
