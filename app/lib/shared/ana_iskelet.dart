import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Alt menüyü taşıyan ana iskelet (Ana Sayfa · Cariler · Ürünler · Raporlar).
class AnaIskelet extends StatelessWidget {
  const AnaIskelet({super.key, required this.kabuk});

  final StatefulNavigationShell kabuk;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: kabuk,
      bottomNavigationBar: NavigationBar(
        selectedIndex: kabuk.currentIndex,
        onDestinationSelected: (i) =>
            kabuk.goBranch(i, initialLocation: i == kabuk.currentIndex),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Ana Sayfa'),
          NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'Cariler'),
          NavigationDestination(icon: Icon(Icons.inventory_2_outlined), selectedIcon: Icon(Icons.inventory_2), label: 'Ürünler'),
          NavigationDestination(icon: Icon(Icons.bar_chart_outlined), selectedIcon: Icon(Icons.bar_chart), label: 'Raporlar'),
        ],
      ),
    );
  }
}
