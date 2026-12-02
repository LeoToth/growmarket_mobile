import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../services/feriados_service.dart';
import 'widgets.dart';

class RelatoriosScreen extends StatefulWidget {
  const RelatoriosScreen({super.key});

  @override
  State<RelatoriosScreen> createState() => _RelatoriosScreenState();
}

class _RelatoriosScreenState extends State<RelatoriosScreen> {
  String _periodo = 'mensal';
  DateTimeRange? _intervalo;
  late Future<Relatorio> _futuro;
  late Future<Feriado?> _feriado;

  @override
  void initState() {
    super.initState();
    _futuro = _carregar();
    _feriado = FeriadosService.proximo();
  }

  Future<Relatorio> _carregar() {
    final hoje = DateTime.now();
    final h0 = DateTime(hoje.year, hoje.month, hoje.day);
    DateTime inicio;
    DateTime fim = h0.add(const Duration(days: 1));
    switch (_periodo) {
      case 'diario':
        inicio = h0;
        break;
      case 'semanal':
        inicio = h0.subtract(const Duration(days: 6));
        break;
      case 'custom':
        final i = _intervalo!;
        inicio = DateTime(i.start.year, i.start.month, i.start.day);
        fim = DateTime(i.end.year, i.end.month, i.end.day).add(const Duration(days: 1));
        break;
      default:
        inicio = DateTime(hoje.year, hoje.month, 1);
    }
    return repo.relatorio(inicio, fim);
  }

  void _recarregar() => setState(() => _futuro = _carregar());

  Future<void> _escolherIntervalo() async {
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      locale: const Locale('pt', 'BR'),
    );
    if (r == null) return;
    _intervalo = r;
    _periodo = 'custom';
    _recarregar();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Relatorio>(
      future: _futuro,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(child: Text('Erro: ${msgErro(snap.error!)}'));
        }
        final r = snap.data!;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'diario', label: Text('Diário')),
                    ButtonSegment(value: 'semanal', label: Text('Semanal')),
                    ButtonSegment(value: 'mensal', label: Text('Mensal')),
                  ],
                  selected: _periodo == 'custom' ? <String>{} : <String>{_periodo},
                  emptySelectionAllowed: true,
                  showSelectedIcon: false,
                  onSelectionChanged: (s) {
                    if (s.isEmpty) return;
                    _periodo = s.first;
                    _recarregar();
                  },
                ),
                OutlinedButton.icon(
                  onPressed: _escolherIntervalo,
                  icon: const Icon(Icons.date_range),
                  label: Text(_periodo == 'custom' && _intervalo != null
                      ? '${dataBr(dataSql(_intervalo!.start))} a ${dataBr(dataSql(_intervalo!.end))}'
                      : 'Período específico'),
                ),
                IconButton(
                  tooltip: 'Atualizar',
                  onPressed: _recarregar,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                Indicador(
                    titulo: 'Vendas pagas (sem frete)',
                    valor: moeda(r.vendas),
                    icone: Icons.point_of_sale),
                Indicador(
                    titulo: 'Estornos (${r.qtdeEstornos})',
                    valor: r.estornos > 0 ? '- ${moeda(r.estornos)}' : moeda(0),
                    icone: Icons.undo),
                Indicador(
                    titulo: 'Faturamento líquido',
                    valor: moeda(r.faturamento),
                    icone: Icons.payments_outlined),
                Indicador(
                    titulo: 'Pedidos pagos',
                    valor: '${r.qtdePedidos}',
                    icone: Icons.receipt_long_outlined),
                Indicador(
                    titulo: 'Ticket médio', valor: moeda(r.ticketMedio), icone: Icons.trending_up),
                Indicador(
                    titulo: 'Horário de pico',
                    valor: r.horaPico ?? '-',
                    icone: Icons.schedule),
              ],
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: Text(
                'Líquido = vendas pagas − estornos. O frete não entra. A venda fica no dia em que foi '
                'feita; o estorno entra com valor negativo no dia em que foi registrado.',
                style: TextStyle(fontSize: 12),
              ),
            ),
            _cartaoFeriado(),
            Secao(
              titulo: 'Vendas por dia',
              filho: r.vendasPorDia.isEmpty
                  ? const Vazio('Sem vendas pagas no período.')
                  : _Barras(dados: r.vendasPorDia),
            ),
            LayoutBuilder(builder: (context, c) {
              final duas = c.maxWidth >= 700;
              final mais = Secao(titulo: 'Mais vendidos', filho: _ranking(r.maisVendidos));
              final menos = Secao(titulo: 'Menos vendidos', filho: _ranking(r.menosVendidos));
              return duas
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [Expanded(child: mais), const SizedBox(width: 8), Expanded(child: menos)],
                    )
                  : Column(children: [mais, menos]);
            }),
            Secao(
              titulo: 'Tamanhos que mais saem',
              filho: r.tamanhosMaisVendidos.isEmpty
                  ? const Text('Cadastre o tamanho nos produtos para ver este ranking.')
                  : _ranking(r.tamanhosMaisVendidos, sufixo: 'un.'),
            ),
            Secao(
              titulo: 'Estoque baixo (até $estoqueBaixoLimite un.)',
              filho: r.estoqueBaixo.isEmpty
                  ? const Text('Nenhum produto com estoque baixo.')
                  : Column(
                      children: [
                        for (final p in r.estoqueBaixo)
                          ListTile(
                            dense: true,
                            leading: Icon(Icons.warning_amber_rounded, color: Colors.orange.shade800),
                            title: Text(p.nome),
                            trailing: Text('${p.estoque} un.'),
                          ),
                      ],
                    ),
            ),
            Secao(
              titulo: 'Parados há 30+ dias (sugestão de desconto)',
              filho: r.parados.isEmpty
                  ? const Text('Nenhuma peça parada.')
                  : Column(
                      children: [
                        for (final p in r.parados)
                          ListTile(
                            dense: true,
                            leading: const Icon(Icons.sell_outlined),
                            title: Text(p.nome),
                            subtitle: Text('${p.estoque} un. em estoque'),
                            trailing: Text(moeda(p.preco)),
                          ),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _ranking(List<MapEntry<String, int>> itens, {String sufixo = 'vendidos'}) {
    if (itens.isEmpty) return const Text('Sem dados no período.');
    return Column(
      children: [
        for (var i = 0; i < itens.length; i++)
          ListTile(
            dense: true,
            leading: CircleAvatar(radius: 12, child: Text('${i + 1}', style: const TextStyle(fontSize: 12))),
            title: Text(itens[i].key),
            trailing: Text('${itens[i].value} $sufixo'),
          ),
      ],
    );
  }

  Widget _cartaoFeriado() {
    return FutureBuilder<Feriado?>(
      future: _feriado,
      builder: (context, s) {
        final f = s.data;
        if (f == null) return const SizedBox.shrink();
        final dias = f.data.difference(DateTime.now()).inDays + 1;
        final quando = DateFormat("dd/MM (EEEE)", 'pt_BR').format(f.data);
        return Secao(
          titulo: 'Calendário',
          filho: Text('Próximo feriado: ${f.nome}, $quando — em $dias dia(s). '
              'Bom momento para planejar campanha e conferir estoque.'),
        );
      },
    );
  }
}

/// Gráfico de barras simples feito só com widgets (sem pacote externo).
class _Barras extends StatelessWidget {
  final List<MapEntry<String, double>> dados;
  const _Barras({required this.dados});

  @override
  Widget build(BuildContext context) {
    final maior = dados.map((e) => e.value).reduce(max);
    final cor = Theme.of(context).colorScheme.primary;
    const altura = 120.0;
    return SizedBox(
      height: altura + 36,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < dados.length; i++)
            Expanded(
              child: Tooltip(
                message: '${dataBr(dados[i].key)}: ${moeda(dados[i].value)}',
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Container(
                      height: maior == 0 ? 0 : altura * dados[i].value / maior,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: cor,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                      ),
                    ),
                    const SizedBox(height: 4),
                    SizedBox(
                      height: 28,
                      child: (dados.length <= 12 || i % 5 == 0)
                          ? Text(
                              dados[i].key.length >= 10
                                  ? '${dados[i].key.substring(8, 10)}/${dados[i].key.substring(5, 7)}'
                                  : dados[i].key,
                              style: const TextStyle(fontSize: 10),
                            )
                          : null,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
