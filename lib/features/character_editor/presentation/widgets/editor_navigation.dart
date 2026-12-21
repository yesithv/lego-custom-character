import 'package:flutter/material.dart';

import '../../../../core/l10n/app_localizations.dart';
import '../../../../core/services/ui_feedback.dart';

// Jerarquía visual del editor de personajes, al estilo de los encabezados de
// una página web:
//
// - **H1 · Categoría** ([EditorCategoryTabBar]): la navegación principal
//   (Cabeza, Cabello, Torso, Piernas, Accesorios). Icono + texto grande dentro
//   de una píldora amarilla; es lo más prominente de la zona de ajustes.
// - **H2 · Sección** ([EditorSection] / [EditorSectionHeader]): cada grupo de
//   ajustes dentro de una categoría (Color de piel, Ojos, Cejas…). Barra de
//   acento + título, dentro de una tarjeta propia que delimita el grupo.
// - **Opción**: los chips seleccionables, el nivel más bajo.
//
// Los tamaños viven en [EditorTypography] para que la jerarquía sea una regla
// verificable (H1 > H2 > opción) y no un acuerdo implícito entre widgets.

/// Categorías (H1) del editor, en el orden en que aparecen en la barra.
enum EditorCategory {
  head('tab_head', Icons.face_rounded),
  hair('tab_hair', Icons.content_cut_rounded),
  torso('tab_torso', Icons.checkroom_rounded),
  legs('tab_legs', Icons.directions_walk_rounded),
  accessories('tab_accessories', Icons.backpack_rounded);

  const EditorCategory(this.labelKey, this.icon);

  /// Clave de traducción de la etiqueta (ver `app_strings.dart`).
  final String labelKey;

  /// Icono que acompaña a la etiqueta para reconocer la categoría de un vistazo.
  final IconData icon;
}

/// Escala tipográfica del editor: H1 (categoría) > H2 (sección) > opción.
class EditorTypography {
  EditorTypography._();

  /// H1 · etiqueta de categoría en la barra de navegación.
  static const TextStyle h1 = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w900,
    letterSpacing: 0.2,
  );

  /// Tamaño del icono que acompaña a cada categoría (H1).
  static const double h1IconSize = 22;

  /// H2 · título de una sección dentro de la categoría activa.
  static const TextStyle h2 = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w800,
    letterSpacing: 0.3,
    color: Colors.white,
  );

  /// Texto de las opciones seleccionables (chips).
  static const TextStyle option = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
  );
}

/// Colores de la navegación del editor (tema oscuro de la pantalla).
class EditorColors {
  EditorColors._();

  /// Acento de marca: píldora de la categoría activa y barra del H2.
  static const Color accent = Color(0xFFFFD700);

  /// Fondo de la barra de categorías (H1).
  static const Color navBackground = Color(0xFF121A2C);

  /// Línea que separa la barra de categorías del contenido.
  static const Color navDivider = Color(0xFF2E3A52);

  /// Fondo de la zona de contenido (debajo de la barra).
  static const Color contentBackground = Color(0xFF0E1424);

  /// Fondo de la tarjeta de cada sección (H2).
  static const Color sectionSurface = Color(0xFF161F35);

  /// Borde de la tarjeta de cada sección (H2).
  static const Color sectionBorder = Color(0xFF26324D);
}

/// Barra de navegación principal (H1) con las categorías del editor.
///
/// Debe tener un [DefaultTabController] por encima con `length` igual al
/// número de [categories].
class EditorCategoryTabBar extends StatelessWidget {
  final List<EditorCategory> categories;

  const EditorCategoryTabBar({super.key, required this.categories});

  static final BorderRadius _pillRadius = BorderRadius.circular(14);

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: EditorColors.navBackground,
        border: Border(
          bottom: BorderSide(color: EditorColors.navDivider, width: 1.5),
        ),
      ),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: TabBar(
        onTap: (_) => UiFeedback.tap(),
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
        dividerColor: Colors.transparent,
        indicatorSize: TabBarIndicatorSize.tab,
        indicator: BoxDecoration(
          color: EditorColors.accent,
          borderRadius: _pillRadius,
        ),
        splashBorderRadius: _pillRadius,
        labelColor: Colors.black87,
        unselectedLabelColor: Colors.white70,
        labelStyle: EditorTypography.h1,
        // Mismo tamaño que la seleccionada: solo cambia el peso, así el texto
        // no "salta" al cambiar de categoría.
        unselectedLabelStyle:
            EditorTypography.h1.copyWith(fontWeight: FontWeight.w700),
        tabs: [
          for (final category in categories) _CategoryTab(category: category),
        ],
      ),
    );
  }
}

class _CategoryTab extends StatelessWidget {
  final EditorCategory category;

  const _CategoryTab({required this.category});

  @override
  Widget build(BuildContext context) {
    return Tab(
      height: 44,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(category.icon, size: EditorTypography.h1IconSize),
            const SizedBox(width: 8),
            Text(context.l10n.tr(category.labelKey)),
          ],
        ),
      ),
    );
  }
}

/// Encabezado de sección (H2): barra de acento + título, con un control
/// opcional a la derecha (p. ej. un interruptor).
///
/// El título se anuncia como encabezado a los lectores de pantalla.
class EditorSectionHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;

  const EditorSectionHeader({super.key, required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 18,
          decoration: BoxDecoration(
            color: EditorColors.accent,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Semantics(
            header: true,
            container: true,
            child: Text(
              title,
              style: EditorTypography.h2,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// Sección (H2) de una categoría: tarjeta con su [EditorSectionHeader] y, si
/// hay, el contenido debajo. Agrupa visualmente cada bloque de ajustes.
class EditorSection extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final Widget? child;

  const EditorSection({
    super.key,
    required this.title,
    this.trailing,
    this.child,
  });

  /// Separación vertical entre secciones consecutivas.
  static const double spacing = 14;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: spacing),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: EditorColors.sectionSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: EditorColors.sectionBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          EditorSectionHeader(title: title, trailing: trailing),
          if (child != null) ...[
            const SizedBox(height: 12),
            child!,
          ],
        ],
      ),
    );
  }
}
