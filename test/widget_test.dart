import 'package:flutter_test/flutter_test.dart';
import 'package:growmarket_app/services/frete_service.dart';
import 'package:growmarket_app/services/pix_service.dart';

void main() {
  test('CRC16-CCITT do Pix confere com o valor de referência', () {
    expect(PixService.crc16('123456789'), '29B1');
  });

  test('Pix copia e cola termina com CRC de 4 caracteres e contém o valor', () {
    final codigo = PixService.gerar(
      chave: 'loja@exemplo.com',
      nome: 'Lojinha da Vits',
      cidade: 'Sao Caetano do Sul',
      valor: 12.5,
    );
    expect(codigo.contains('br.gov.bcb.pix'), isTrue);
    expect(codigo.contains('12.50'), isTrue);
    final semCrc = codigo.substring(0, codigo.length - 4);
    expect(codigo.substring(codigo.length - 4), PixService.crc16(semCrc));
  });

  test('Frete por faixa de CEP', () {
    final local = FreteService.estimar('09010-000')!;
    expect(local.valor, 12.90);
    expect(local.prazoDias, 2);
    expect(FreteService.estimar('123'), isNull);
    expect(FreteService.estimar('01310-100')!.regiao, 'Grande São Paulo');
  });
}
