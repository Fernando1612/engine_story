import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/theme_provider.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final mode = ref.watch(themeNotifierProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text('Engine Stories', style: GoogleFonts.inter()),
        elevation: 0,
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Tema',
            icon: Icon(mode == ThemeMode.dark ? Icons.dark_mode : Icons.light_mode),
            onSelected: (value) {
              final notifier = ref.read(themeNotifierProvider.notifier);
              if (value == 'light') notifier.setMode(ThemeMode.light);
              if (value == 'dark') notifier.setMode(ThemeMode.dark);
              if (value == 'system') notifier.setMode(ThemeMode.system);
            },
            itemBuilder: (context) => [
              PopupMenuItem(value: 'light', child: Row(children: [Icon(Icons.light_mode), SizedBox(width: 8), Text('Claro')])),
              PopupMenuItem(value: 'dark', child: Row(children: [Icon(Icons.dark_mode), SizedBox(width: 8), Text('Oscuro')])),
              PopupMenuItem(value: 'system', child: Row(children: [Icon(Icons.phone_android), SizedBox(width: 8), Text('Sistema')])),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 12),
                // Sección: Creadores
                Text('Creadores', style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Text(
                  'Gestiona tus proyectos: crea historias nuevas o edita las que tienes en curso.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () => context.push('/read'), // mis proyectos
                        icon: const Icon(Icons.dashboard_customize),
                        label: Text('Mis proyectos', style: GoogleFonts.inter()),
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size.fromHeight(56),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => context.push('/create'),
                        icon: const Icon(Icons.add_circle_outline),
                        label: Text('Crear historia', style: GoogleFonts.inter()),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(56),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 28),
                Divider(color: theme.colorScheme.surfaceContainerHighest),
                const SizedBox(height: 12),

                // Sección: Lectores
                Text('Lectores', style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Text(
                  'Accede a tu biblioteca, continúa donde ibas y explora historias disponibles para descargar.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => context.push('/library'), // biblioteca local
                        icon: const Icon(Icons.chrome_reader_mode),
                        label: Text('Mi biblioteca', style: GoogleFonts.inter()),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(56),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => context.push('/explore'),
                        icon: const Icon(Icons.explore),
                        label: Text('Explorar catálogo', style: GoogleFonts.inter()),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(56),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 36),
                Center(child: Text('Engine Stories — MVP', style: theme.textTheme.titleMedium)),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
