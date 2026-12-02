import 'package:flutter/material.dart';

import '../data/repository.dart';
import 'clientes_screen.dart';
import 'fornecedores_screen.dart';
import 'login_screen.dart';
import 'mensagens_screen.dart';
import 'pedidos_screen.dart';
import 'pix_dialog.dart';
import 'produtos_screen.dart';
import 'relatorios_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _indice = 0;

  static const _titulos = ['Relatórios', 'Produtos', 'Pedidos', 'Clientes', 'Mensagens', 'Fornecedores'];
  static const _icones = [
    Icons.bar_chart,
    Icons.checkroom,
    Icons.shopping_bag_outlined,
    Icons.people_outline,
    Icons.chat_bubble_outline,
    Icons.local_shipping_outlined,
  ];

  Widget _pagina() {
    switch (_indice) {
      case 0:
        return const RelatoriosScreen();
      case 1:
        return const ProdutosScreen();
      case 2:
        return const PedidosScreen();
      case 3:
        return const ClientesScreen();
      case 4:
        return const MensagensScreen();
      default:
        return const FornecedoresScreen();
    }
  }

  void _sair() {
    Sessao.usuario = null;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final largo = MediaQuery.of(context).size.width >= 800;
    return Scaffold(
      appBar: AppBar(
        title: Text('GrowMarket · ${_titulos[_indice]}'),
        actions: [
          IconButton(
            tooltip: 'Configurar chave Pix',
            icon: const Icon(Icons.qr_code_2),
            onPressed: () => configurarPix(context),
          ),
          IconButton(
            tooltip: 'Sair (${Sessao.usuario?.nome ?? ''})',
            icon: const Icon(Icons.logout),
            onPressed: _sair,
          ),
        ],
      ),
      body: Row(
        children: [
          if (largo)
            NavigationRail(
              selectedIndex: _indice,
              extended: MediaQuery.of(context).size.width >= 1100,
              onDestinationSelected: (i) => setState(() => _indice = i),
              destinations: [
                for (var i = 0; i < _titulos.length; i++)
                  NavigationRailDestination(icon: Icon(_icones[i]), label: Text(_titulos[i])),
              ],
            ),
          Expanded(child: KeyedSubtree(key: ValueKey(_indice), child: _pagina())),
        ],
      ),
      bottomNavigationBar: largo
          ? null
          : NavigationBar(
              selectedIndex: _indice,
              onDestinationSelected: (i) => setState(() => _indice = i),
              destinations: [
                for (var i = 0; i < _titulos.length; i++)
                  NavigationDestination(icon: Icon(_icones[i]), label: _titulos[i]),
              ],
            ),
    );
  }
}
