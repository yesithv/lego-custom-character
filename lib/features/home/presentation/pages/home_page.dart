import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/l10n/app_localizations.dart';
import '../../../../core/services/ui_feedback.dart';
import '../../../../core/test_mode/test_mode.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../character_editor/domain/entities/character.dart';
import '../../../character_editor/presentation/bloc/character_editor_bloc.dart';
import '../../../character_editor/presentation/bloc/character_editor_event.dart';
import '../../../character_editor/presentation/bloc/character_editor_state.dart';
import '../../../character_editor/presentation/widgets/character_preview.dart';
import '../../../economy/presentation/bloc/wallet_bloc.dart';
import '../../../economy/presentation/bloc/wallet_state.dart';
import '../../../economy/presentation/widgets/wallet_icon.dart';
import '../../../monetization/domain/repositories/store_repository.dart';
import '../widgets/roulette_button.dart';
import '../../../runner/presentation/pages/world_selection_page.dart';

/// Pantalla principal enfocada en la carrera: el CTA dominante es "¡JUGAR!",
/// y el editor de personajes queda como acción secundaria.
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => sl<CharacterEditorBloc>()..add(const LoadCharacters()),
      child: const _HomeView(),
    );
  }
}

class _HomeView extends StatelessWidget {
  const _HomeView();

  /// Abre el ranking directamente (el primer mundo por defecto). La pantalla
  /// de ranking ya trae los chips para cambiar de mundo, así que no hace falta
  /// un selector previo .
  void _openRanking(BuildContext context) {
    final world = worlds.first;
    context.goNamed(
      'ranking',
      pathParameters: {'worldId': world.id},
      extra: {
        'worldName': world.name,
        'worldEmoji': world.emoji,
        'worldColor': world.color,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1466C8), Color(0xFF0A4A9E), Color(0xFF063574)],
          ),
        ),
        child: CustomPaint(
          painter: _DotGridPainter(),
          child: SafeArea(
            child: Padding(
              padding: AppSpacing.horizontalOnly,
              // El árbol reacciona en vivo al modo de prueba (banner + ruleta).
              child: ValueListenableBuilder<bool>(
                valueListenable: TestMode.instance.enabled,
                builder: (context, testOn, _) => Column(
                children: [
                  // Oferta de bienvenida (una vez por sesión, si no se posee).
                  const _FirstRunOffer(),
                  // Barra superior: monedas + gemas + tienda + ruleta diaria
                  Padding(
                    padding: const EdgeInsets.only(top: 32, bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _HomeCoinBadge(),
                        const Spacer(),
                        // El saldo de gemas cambia al ganar misiones en carrera;
                        // se rebuildea con el wallet para reflejarlo al volver.
                        BlocBuilder<WalletBloc, WalletState>(
                          // Sin `const`: fuerza el rebuild del chip cuando cambia
                          // el wallet (p. ej. tras ganar gemas por misiones).
                          builder: (context, _) => _HomeGemChip(),
                        ),
                        const SizedBox(width: 12),
                        _StoreButton(onTap: () => context.pushNamed('store')),
                        const SizedBox(width: 18),
                        BlocBuilder<WalletBloc, WalletState>(
                          builder: (context, walletState) => RouletteButton(
                            available:
                                walletState.wallet.canClaimRoulette,
                            onTap: () => context.goNamed('roulette'),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Aviso del modo de prueba (solo cuando está encendido)
                  if (testOn)
                    _TestModeBanner(
                      onTap: () => _openTestModeSheet(context),
                    ),

                  const Spacer(flex: 2),

                  // Título compacto tipo píldora. Mantener pulsado 10 s abre el
                  // interruptor del modo de prueba (atajo interno). En la build
                  // de tienda el modo no está disponible, así que el atajo no
                  // abre nada (ver TestMode.isAvailable).
                  _TitlePill(
                    onSecretHold: () {
                      if (TestMode.instance.isAvailable) {
                        _openTestModeSheet(context);
                      }
                    },
                  ),
                  const Spacer(flex: 2),

                  // Corredor activo sobre pedestal
                  const _ActiveCharacterCard(),
                  const Spacer(flex: 3),

                  // CTA principal: correr
                  _PlayButton(onTap: () => context.goNamed('worlds')),
                  const SizedBox(height: 20),

                  // Acciones secundarias en fila: personajes + ranking
                  Row(
                    children: [
                      Expanded(
                        child: _SecondaryTile(
                          icon: Icons.face_retouching_natural,
                          label: context.l10n.tr('my_characters'),
                          iconColor: Colors.white,
                          onTap: () => context.goNamed('gallery'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _SecondaryTile(
                          icon: Icons.emoji_events_rounded,
                          label: context.l10n.tr('view_ranking'),
                          iconColor: const Color(0xFFFFD700),
                          onTap: () => _openRanking(context),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                ],
              ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Hoja inferior con el interruptor del modo de prueba y el detalle de lo
  /// que desbloquea. Accesible manteniendo pulsado el título de la app.
  void _openTestModeSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF0A2A55),
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _TestModeSheet(
        onOpenAnalytics: () {
          Navigator.pop(context);
          context.pushNamed('analytics-debug');
        },
      ),
    );
  }
}

/// Botón de acceso a la Tienda en la barra superior. Cuadro redondeado (a juego
/// con la forma del botón de la ruleta), no círculo.
class _StoreButton extends StatelessWidget {
  final VoidCallback onTap;
  const _StoreButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    return Material(
      color: const Color(0xFF063574).withValues(alpha: 0.6),
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: const BorderSide(color: Color(0xFFFFD700), width: 2),
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: UiFeedback.wrap(onTap),
        // Recuadro más ancho para que el emoji tenga aire a los lados.
        child: const SizedBox(
          width: 54,
          height: 48,
          // Mismo ícono de tienda que el título de la página de la Tienda (🛍️)
          // para tener una sola imagen de tienda en todo el juego.
          child: Center(child: Text('🛍️', style: TextStyle(fontSize: 24))),
        ),
      ),
    );
  }
}

/// Botón principal "¡JUGAR!" con efecto 3D de bloque: base dorada sólida
/// debajo (sin blur) más una sombra suave. Se hunde ligeramente al pulsar.
class _PlayButton extends StatefulWidget {
  final VoidCallback onTap;
  const _PlayButton({required this.onTap});

  @override
  State<_PlayButton> createState() => _PlayButtonState();
}

class _PlayButtonState extends State<_PlayButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    // Al presionar, el botón baja y la base sólida se reduce → sensación de clic.
    final double drop = _pressed ? 3 : 7;
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: UiFeedback.wrap(widget.onTap),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 70),
        width: double.infinity,
        height: 68,
        transform: Matrix4.translationValues(0, _pressed ? 4 : 0, 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFFE24D), Color(0xFFFFCE1F)],
          ),
          boxShadow: [
            // Base dorada sólida (efecto bloque 3D)
            BoxShadow(
              color: const Color(0xFFC99700),
              offset: Offset(0, drop),
              blurRadius: 0,
            ),
            // Sombra suave de apoyo
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.28),
              offset: Offset(0, drop + 3),
              blurRadius: 12,
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.play_arrow_rounded,
                size: 32, color: Color(0xFF3D2C00)),
            const SizedBox(width: 8),
            Text(
              context.l10n.tr('action_play'),
              style: const TextStyle(
                color: Color(0xFF3D2C00),
                fontWeight: FontWeight.w900,
                fontSize: 24,
                letterSpacing: 2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Píldora de título con bandera a cuadros, como en el diseño.
///
/// Esconde el atajo al modo de prueba: hay que **mantener pulsado 10 segundos
/// seguidos** para que se dispare [onSecretHold]. Es deliberadamente largo y sin
/// ninguna pista visual para que un niño no lo encuentre por accidente (el modo
/// de prueba desbloquea todo el contenido de pago).
class _TitlePill extends StatefulWidget {
  final VoidCallback? onSecretHold;
  const _TitlePill({this.onSecretHold});

  @override
  State<_TitlePill> createState() => _TitlePillState();
}

class _TitlePillState extends State<_TitlePill> {
  static const _holdDuration = Duration(seconds: 10);
  Timer? _timer;

  void _startHold() {
    _timer?.cancel();
    _timer = Timer(_holdDuration, () {
      _timer = null;
      widget.onSecretHold?.call();
    });
  }

  void _cancelHold() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Listener (y no GestureDetector.onLongPress, que salta a los 500 ms) para
    // poder exigir una pulsación mucho más larga.
    return Listener(
      onPointerDown: (_) => _startHold(),
      onPointerUp: (_) => _cancelHold(),
      onPointerCancel: (_) => _cancelHold(),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFF063574).withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: Colors.white24, width: 1.5),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('🏁', style: TextStyle(fontSize: 22)),
            SizedBox(width: 10),
            Text(
              'RUN FOR WIN',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 22,
                letterSpacing: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Banda superior que avisa de que el modo de prueba está encendido.
class _TestModeBanner extends StatelessWidget {
  final VoidCallback onTap;
  const _TestModeBanner({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: UiFeedback.wrap(onTap),
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF7C4DFF).withValues(alpha: 0.28),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFB388FF), width: 1.5),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text('🧪', style: TextStyle(fontSize: 16)),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                context.l10n.tr('home_test_banner'),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                  letterSpacing: 0.3,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Contenido de la hoja inferior del modo de prueba: interruptor + detalle.
class _TestModeSheet extends StatelessWidget {
  final VoidCallback onOpenAnalytics;
  const _TestModeSheet({required this.onOpenAnalytics});

  static List<(String, String)> _perksFor(AppLocalizations l10n) => [
        ('🎡', l10n.tr('home_perk_roulette')),
        ('🧩', l10n.tr('home_perk_accessories')),
        ('🗺️', l10n.tr('home_perk_worlds')),
        ('🏁', l10n.tr('home_perk_short_track')),
        ('💪', l10n.tr('home_perk_weak_boss')),
      ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 4, 22, 24),
        child: ValueListenableBuilder<bool>(
          valueListenable: TestMode.instance.enabled,
          // Desplazable: en pantallas bajas (o en horizontal) el contenido
          // supera el alto del bottom sheet y, sin scroll, la Column desborda
          // (RenderFlex overflow). Con el scroll simplemente se puede arrastrar.
          builder: (context, isOn, _) => SingleChildScrollView(
            child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text('🧪', style: TextStyle(fontSize: 24)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      context.l10n.tr('test_mode'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 20,
                      ),
                    ),
                  ),
                  Switch(
                    value: isOn,
                    activeThumbColor: const Color(0xFFB388FF),
                    onChanged: UiFeedback.wrapValue((v) => TestMode.instance.isOn = v),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                isOn
                    ? context.l10n.tr('test_mode_on_desc')
                    : context.l10n.tr('test_mode_off_desc'),
                style: const TextStyle(color: Colors.white60, fontSize: 13),
              ),
              const SizedBox(height: 16),
              ..._perksFor(context.l10n).map(
                (p) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.$1, style: const TextStyle(fontSize: 16)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          p.$2,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                context.l10n.tr('test_mode_footer'),
                style: const TextStyle(color: Colors.white38, fontSize: 12),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: UiFeedback.wrap(onOpenAnalytics),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white30),
                  minimumSize: const Size(double.infinity, 44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Text('📊', style: TextStyle(fontSize: 16)),
                label: Text(context.l10n.tr('view_analytics_panel')),
              ),
            ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Botón cuadrado de acción secundaria (personajes / ranking) con icono arriba.
class _SecondaryTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color iconColor;
  final VoidCallback onTap;

  const _SecondaryTile({
    required this.icon,
    required this.label,
    required this.iconColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          // Base sólida para dar el mismo efecto 3D de bloque que el CTA.
          BoxShadow(
            color: const Color(0xFF042A5C),
            offset: const Offset(0, 4),
            blurRadius: 0,
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.22),
            offset: const Offset(0, 6),
            blurRadius: 10,
          ),
        ],
      ),
      child: Material(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: UiFeedback.wrap(onTap),
          child: Container(
            height: 74,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white24, width: 1.5),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 24, color: iconColor),
                const SizedBox(height: 6),
                Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Patrón de puntos sutil sobre el fondo azul.
class _DotGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.05);
    const spacing = 34.0;
    const radius = 3.0;
    for (double y = spacing; y < size.height; y += spacing) {
      for (double x = spacing; x < size.width; x += spacing) {
        canvas.drawCircle(Offset(x, y), radius, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Billetera del home: ilustración (sin cifras) de la que asoman la moneda y la
/// gema del juego. Tocarla abre "Mi Billetera", donde sí se ven los saldos.
class _HomeCoinBadge extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    // Mismo recuadro (54×48) que el botón de la Tienda para igualar su tamaño
    // visible; la ilustración va centrada dentro.
    return Material(
      color: const Color(0xFF063574).withValues(alpha: 0.6),
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: const BorderSide(color: Color(0xFFA9743F), width: 2),
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: UiFeedback.wrap(() => context.pushNamed('wallet')),
        child: const SizedBox(
          width: 54,
          height: 48,
          child: Center(child: WalletIcon(size: 46)),
        ),
      ),
    );
  }
}

/// Chip de gemas de la barra superior: muestra el saldo y un "+" que invita a
/// conseguir más. Tocarlo abre la canjería de gemas (donde, si faltan, hay un
/// puente directo a la Tienda). Da visibilidad a la moneda dura para crear el
/// deseo de tener más.
class _HomeGemChip extends StatefulWidget {
  const _HomeGemChip();

  @override
  State<_HomeGemChip> createState() => _HomeGemChipState();
}

class _HomeGemChipState extends State<_HomeGemChip> {
  int get _gems => sl<StoreRepository>().entitlementsSync().gems;

  Future<void> _open() async {
    await context.pushNamed('gems');
    if (mounted) setState(() {}); // refresca el saldo al volver
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    return Material(
      color: const Color(0xFF063574).withValues(alpha: 0.6),
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: const BorderSide(color: Color(0xFF7FD6FF), width: 2),
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: UiFeedback.wrap(_open),
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('💎', style: TextStyle(fontSize: 18)),
              const SizedBox(width: 5),
              Text(
                '$_gems',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                ),
              ),
              const SizedBox(width: 4),
              Container(
                width: 18,
                height: 18,
                decoration: const BoxDecoration(
                  color: Color(0xFF7FD6FF),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.add_rounded,
                    color: Color(0xFF063574), size: 15),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Oferta de bienvenida: la primera vez que se ve el Home en una sesión (y si
/// aún no se posee el pack de bienvenida), propone la oferta única que dispara
/// la primera compra. No renderiza nada; solo lanza el diálogo tras el frame.
/// La compra en sí sigue pasando por la compuerta parental en la Tienda.
class _FirstRunOffer extends StatefulWidget {
  const _FirstRunOffer();

  @override
  State<_FirstRunOffer> createState() => _FirstRunOfferState();
}

class _FirstRunOfferState extends State<_FirstRunOffer> {
  /// Se muestra una sola vez por ejecución de la app (no en cada rebuild).
  static bool _shownThisSession = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShow());
  }

  void _maybeShow() {
    if (_shownThisSession || !mounted) return;
    final ent = sl<StoreRepository>().entitlementsSync();
    if (ent.owns('bundle_starter')) return; // ya lo compró: no molestar
    _shownThisSession = true;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF152238),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(
          context.l10n.tr('welcome_offer_title'),
          style: const TextStyle(
            color: Color(0xFFFFD700),
            fontWeight: FontWeight.w900,
          ),
        ),
        content: Text(
          context.l10n.tr('welcome_offer_body'),
          style: const TextStyle(color: Colors.white70, height: 1.35),
        ),
        actions: [
          TextButton(
            onPressed: UiFeedback.wrap(() => Navigator.pop(dialogContext)),
            child: Text(
              context.l10n.tr('welcome_offer_later'),
              style: const TextStyle(color: Colors.white54),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFFD700),
              foregroundColor: const Color(0xFF3D2C00),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: UiFeedback.wrap(() {
              Navigator.pop(dialogContext);
              context.pushNamed('store');
            }),
            child: Text(
              context.l10n.tr('welcome_offer_cta'),
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

class _ActiveCharacterCard extends StatelessWidget {
  const _ActiveCharacterCard();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CharacterEditorBloc, CharacterEditorState>(
      builder: (context, state) {
        if (state.status == EditorStatus.loading) {
          return const SizedBox(
            height: 150,
            child: Center(
              child: CircularProgressIndicator(color: Colors.white54),
            ),
          );
        }

        if (state.characters.isEmpty) {
          return GestureDetector(
            onTap: UiFeedback.wrap(() => context.goNamed('editor-new')),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white24, width: 1.5),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('🧱', style: TextStyle(fontSize: 40)),
                  const SizedBox(height: 8),
                  Text(
                    context.l10n.tr('home_create_runner'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    context.l10n.tr('home_need_char_run'),
                    style: const TextStyle(color: Colors.white60, fontSize: 12),
                  ),
                ],
              ),
            ),
          );
        }

        final Character character = state.characters.first;
        return GestureDetector(
          onTap: UiFeedback.wrap(() => context.goNamed('gallery')),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _CharacterStage(appearance: character.appearance),
              const SizedBox(height: 8),
              Text(
                character.name.isEmpty ? context.l10n.tr('no_name') : character.name,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 26,
                  shadows: [
                    Shadow(color: Colors.black38, blurRadius: 6, offset: Offset(0, 2)),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Personaje sobre un pedestal dorado con halo, como en el diseño.
class _CharacterStage extends StatelessWidget {
  final CharacterAppearance appearance;

  const _CharacterStage({required this.appearance});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 240,
      height: 220,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Halo suave detrás del personaje
          Container(
            width: 150,
            height: 150,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [Color(0x3AFFD700), Color(0x00FFD700)],
              ),
            ),
          ),
          // Pedestal dorado (elipse plana)
          Positioned(
            bottom: 18,
            child: Container(
              width: 200,
              height: 40,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(100),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFFFE24D), Color(0xFFE0A800)],
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFFFD700).withValues(alpha: 0.35),
                    blurRadius: 18,
                    spreadRadius: 1,
                  ),
                ],
              ),
            ),
          ),
          // Personaje apoyado sobre el pedestal
          Positioned(
            bottom: 26,
            child: CharacterPreview(appearance: appearance, size: 120),
          ),
        ],
      ),
    );
  }
}

