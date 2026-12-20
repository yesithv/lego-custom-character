import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/l10n/app_localizations.dart';
import '../../../../core/test_mode/test_mode.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../core/widgets/game_snackbar.dart';
import '../../../economy/domain/entities/part_catalog.dart';
import '../../../economy/presentation/bloc/wallet_bloc.dart';
import '../../../economy/presentation/bloc/wallet_event.dart';
import '../../../economy/presentation/bloc/wallet_state.dart';
import '../../domain/entities/character.dart';
import '../../domain/entities/preset_characters.dart';
import '../bloc/character_editor_bloc.dart';
import '../bloc/character_editor_event.dart';
import '../bloc/character_editor_state.dart';
import '../widgets/character_preview.dart';

/// Largo máximo del nombre de un personaje. Cubre los presets más largos
/// (17 caracteres, p. ej. "Capitán Estrella") con un carácter de margen y
/// mantiene el título del editor corto para dar espacio a los botones.
const int kMaxCharacterNameLength = 18;

class CharacterEditorPage extends StatelessWidget {
  final String? characterId;
  final PresetCharacter? preset;

  const CharacterEditorPage({super.key, this.characterId, this.preset});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) {
        final bloc = sl<CharacterEditorBloc>()..add(const LoadCharacters());
        if (characterId != null) {
          bloc.add(LoadCharacterForEdit(characterId!));
        } else if (preset != null) {
          bloc.add(StartFromPreset(preset!));
        } else {
          bloc.add(const StartNewCharacter());
        }
        return bloc;
      },
      child: const _EditorView(),
    );
  }
}

class _EditorView extends StatefulWidget {
  const _EditorView();

  @override
  State<_EditorView> createState() => _EditorViewState();
}

class _EditorViewState extends State<_EditorView> {
  /// Cuando es true, tras guardar con éxito se va a elegir mundo (correr) en
  /// vez de volver a la galería. Lo activa el botón "Guardar y jugar".
  bool _playAfterSave = false;

  @override
  Widget build(BuildContext context) {
    return BlocListener<CharacterEditorBloc, CharacterEditorState>(
      listenWhen: (prev, curr) =>
          curr.showSaveSuccess || curr.status == EditorStatus.error,
      listener: (context, state) {
        if (state.showSaveSuccess) {
          final goingToGame = _playAfterSave;
          // Si vamos a la partida, no dejamos aviso: navegamos limpio.
          if (!goingToGame) {
            showGameSnackBar(
              context,
              context.l10n.tr('editor_saved'),
              type: GameSnackType.success,
            );
          } else {
            ScaffoldMessenger.of(context).clearSnackBars();
          }
          if (_playAfterSave) {
            _playAfterSave = false;
            final id = state.currentCharacter?.id;
            context.goNamed(
              'worlds',
              queryParameters:
                  id != null ? {'character': id} : const <String, String>{},
            );
          } else {
            context.goNamed('gallery');
          }
        }
        if (state.status == EditorStatus.error && state.errorMessage != null) {
          _playAfterSave = false;
          showGameSnackBar(
            context,
            state.errorMessage!,
            type: GameSnackType.error,
          );
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0E1424),
        appBar: AppBar(
          backgroundColor: const Color(0xFF1466C8),
          elevation: 0,
          // Menos espacio a la izquierda para dejar más ancho a los botones
          // de acción (guardar / guardar y jugar) sin que el nombre los apriete.
          titleSpacing: 0,
          leading: BackButton(
            color: Colors.white,
            onPressed: () => context.goNamed('gallery'),
          ),
          title: BlocBuilder<CharacterEditorBloc, CharacterEditorState>(
            buildWhen: (p, c) => p.currentCharacter?.name != c.currentCharacter?.name,
            builder: (context, state) => Text(
              state.currentCharacter?.name.isEmpty ?? true
                  ? context.l10n.tr('editor_new_character')
                  : state.currentCharacter!.name,
              // El nombre nunca empuja los botones: se recorta con puntos
              // suspensivos si es largo (el límite real es maxLength en el campo).
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                color: Colors.white,
                fontSize: 18,
              ),
            ),
          ),
          actions: [
            // Guardar y correr de una vez con este personaje (botón verde).
            _EditorActionButton(
              tooltip: context.l10n.tr('editor_save_and_play'),
              background: const Color(0xFF43A047),
              icon: Icons.sports_score_rounded,
              iconColor: Colors.white,
              onTap: () {
                _playAfterSave = true;
                context
                    .read<CharacterEditorBloc>()
                    .add(const SaveCurrentCharacter());
              },
            ),
            // Guardar personaje (botón amarillo, con estado de guardado).
            BlocBuilder<CharacterEditorBloc, CharacterEditorState>(
              builder: (context, state) => _EditorActionButton(
                tooltip: context.l10n.tr('editor_save'),
                background: const Color(0xFFFFD700),
                icon: Icons.save_rounded,
                iconColor: Colors.black87,
                isBusy: state.status == EditorStatus.saving,
                onTap: () => context
                    .read<CharacterEditorBloc>()
                    .add(const SaveCurrentCharacter()),
              ),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: BlocBuilder<CharacterEditorBloc, CharacterEditorState>(
          builder: (context, state) {
            if (state.currentCharacter == null) {
              return const Center(child: CircularProgressIndicator());
            }
            return Column(
              children: [
                // Character preview + name
                _PreviewSection(character: state.currentCharacter!),
                // Category tabs
                Expanded(
                  child: _EditorTabs(
                    appearance: state.currentCharacter!.appearance,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PreviewSection extends StatefulWidget {
  final Character character;
  const _PreviewSection({required this.character});

  @override
  State<_PreviewSection> createState() => _PreviewSectionState();
}

class _PreviewSectionState extends State<_PreviewSection> {
  late final TextEditingController _nameController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.character.name);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1466C8), Color(0xFF0A3D80)],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.horizontal,
        16,
        AppSpacing.horizontal,
        24,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Tarjeta translúcida detrás de la figura: hace que cada pieza resalte
          // y que se note al instante cada cambio de personalización.
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white24, width: 1.5),
            ),
            child:
                CharacterPreview(appearance: widget.character.appearance, size: 84),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  context.l10n.tr('editor_name_label'),
                  style: const TextStyle(
                    color: Color(0xFFFFD700),
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                // AppTextField: el teclado se cierra al tocar fuera (pestañas,
                // opciones…), con "Listo" o con su botón ✓, para que no tape
                // el resto del editor tras escribir el nombre.
                AppTextField(
                  controller: _nameController,
                  // Límite de nombre: mantiene el título del editor corto para
                  // que los botones de acción tengan más espacio y sean grandes.
                  maxLength: kMaxCharacterNameLength,
                  onChanged: (v) =>
                      context.read<CharacterEditorBloc>().add(UpdateName(v)),
                  decoration: InputDecoration(
                    hintText: context.l10n.tr('editor_name_hint'),
                    filled: true,
                    fillColor: Colors.white,
                    isDense: true,
                    // Oculta el contador "0/18" para no ensuciar el campo.
                    counterText: '',
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 10),
                _WalletPill(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Píldora con el saldo de monedas del jugador (borde dorado).
class _WalletPill extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return BlocBuilder<WalletBloc, WalletState>(
      builder: (context, state) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: const Color(0xFF063574).withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFFFD700), width: 1.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('🪙', style: TextStyle(fontSize: 14)),
            const SizedBox(width: 6),
            Text(
              '${state.wallet.coins}',
              style: const TextStyle(
                color: Color(0xFFFFD700),
                fontWeight: FontWeight.w900,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Botón de acción del AppBar del editor (guardar / guardar y jugar).
///
/// Cuadrado redondeado grande y con buen área táctil para dedos de niños.
/// Reemplaza a los iconos pequeños anteriores: ~20 % más grande.
class _EditorActionButton extends StatelessWidget {
  final String tooltip;
  final Color background;
  final IconData icon;
  final Color iconColor;
  final VoidCallback onTap;
  final bool isBusy;

  const _EditorActionButton({
    required this.tooltip,
    required this.background,
    required this.icon,
    required this.iconColor,
    required this.onTap,
    this.isBusy = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: background,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: isBusy ? null : onTap,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: isBusy
                  ? SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: iconColor,
                      ),
                    )
                  : Icon(icon, color: iconColor, size: 28),
            ),
          ),
        ),
      ),
    );
  }
}

class _EditorTabs extends StatelessWidget {
  final CharacterAppearance appearance;
  const _EditorTabs({required this.appearance});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      child: Column(
        children: [
          // Fondo oscuro para que las pestañas contrasten con el tema.
          Container(
            color: const Color(0xFF121A2C),
            child: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: const Color(0xFFFFD700),
              unselectedLabelColor: Colors.white70,
              indicatorColor: const Color(0xFFFFD700),
              indicatorWeight: 3,
              labelStyle:
                  const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
              unselectedLabelStyle:
                  const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              tabs: [
                Tab(text: context.l10n.tr('tab_head')),
                Tab(text: context.l10n.tr('tab_hair')),
                Tab(text: context.l10n.tr('tab_torso')),
                Tab(text: context.l10n.tr('tab_legs')),
                Tab(text: context.l10n.tr('tab_accessories')),
              ],
            ),
          ),
          Expanded(
            child: Container(
              color: const Color(0xFF0E1424),
              child: DefaultTextStyle.merge(
                style: const TextStyle(color: Colors.white),
                child: TabBarView(
                  children: [
                    _SkinColorTab(appearance: appearance),
                    _HairTab(appearance: appearance),
                    _TorsoTab(appearance: appearance),
                    _LegsTab(appearance: appearance),
                    _AccessoriesTab(appearance: appearance),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Tab: Skin color + facial features ──────────────────────────────────────

class _SkinColorTab extends StatelessWidget {
  final CharacterAppearance appearance;
  const _SkinColorTab({required this.appearance});

  static const _skinColors = {
    SkinTone.light: Color(0xFFFFDBAC),
    SkinTone.medium: Color(0xFFD4A574),
    SkinTone.dark: Color(0xFF8D5524),
    SkinTone.blue: Colors.blue,
    SkinTone.green: Colors.green,
    SkinTone.purple: Colors.purple,
    SkinTone.orange: Colors.orange,
    SkinTone.silver: Colors.grey,
    SkinTone.gold: Color(0xFFFFD700),
  };

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: AppSpacing.scrollContent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.tr('sec_skin'),
              style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: SkinTone.values.map((tone) {
              final color = _skinColors[tone]!;
              final isSelected = appearance.skinTone == tone;
              return GestureDetector(
                onTap: () => context.read<CharacterEditorBloc>().add(
                      UpdateAppearance(appearance.copyWith(skinTone: tone)),
                    ),
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isSelected
                          ? const Color(0xFFFFD700)
                          : Colors.white24,
                      width: isSelected ? 3 : 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.25),
                        blurRadius: 4,
                      )
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 20),
          Text(context.l10n.tr('sec_eyes'),
              style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          _EnumSelector<EyeStyle>(
            values: EyeStyle.values,
            selected: appearance.eyes,
            label: (e) => context.l10n.tr('eye_${e.name}'),
            onSelect: (e) => context.read<CharacterEditorBloc>().add(
                  UpdateAppearance(appearance.copyWith(eyes: e)),
                ),
          ),
          const SizedBox(height: 16),
          Text(context.l10n.tr('sec_eyebrows'),
              style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          _EnumSelector<EyebrowStyle>(
            values: EyebrowStyle.values,
            selected: appearance.eyebrows,
            label: (e) => context.l10n.tr('eyebrow_${e.name}'),
            onSelect: (e) => context.read<CharacterEditorBloc>().add(
                  UpdateAppearance(appearance.copyWith(eyebrows: e)),
                ),
          ),
          const SizedBox(height: 16),
          Text(context.l10n.tr('sec_mouth'),
              style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          _EnumSelector<MouthStyle>(
            values: MouthStyle.values,
            selected: appearance.mouth,
            label: (e) => context.l10n.tr('mouth_${e.name}'),
            onSelect: (e) => context.read<CharacterEditorBloc>().add(
                  UpdateAppearance(appearance.copyWith(mouth: e)),
                ),
          ),
          const SizedBox(height: 20),
          Text(context.l10n.tr('sec_facial_extra'),
              style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          _EnumSelector<FacialExtra>(
            values: FacialExtra.values,
            selected: appearance.facialExtra,
            label: (e) => context.l10n.tr('facial_${e.name}'),
            onSelect: (e) => context.read<CharacterEditorBloc>().add(
                  UpdateAppearance(appearance.copyWith(facialExtra: e)),
                ),
          ),
        ],
      ),
    );
  }

}

// ── Tab: Hair ───────────────────────────────────────────────────────────────

class _HairTab extends StatelessWidget {
  final CharacterAppearance appearance;
  const _HairTab({required this.appearance});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: AppSpacing.scrollContent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.tr('sec_type'),
              style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          _EnumSelector<HeadwearType>(
            values: HeadwearType.values,
            selected: appearance.headwearType,
            label: (e) => context.l10n.tr('headwear_${e.name}'),
            onSelect: (e) => context.read<CharacterEditorBloc>().add(
                  UpdateAppearance(appearance.copyWith(headwearType: e)),
                ),
          ),
          if (appearance.headwearType == HeadwearType.hair) ...[
            const SizedBox(height: 16),
            Text(context.l10n.tr('sec_hair_style'),
                style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            _EnumSelector<HairStyle>(
              values: HairStyle.values,
              selected: appearance.hairStyle,
              label: (e) => context.l10n.tr('hair_${e.name}'),
              onSelect: (e) => context.read<CharacterEditorBloc>().add(
                    UpdateAppearance(appearance.copyWith(hairStyle: e)),
                  ),
            ),
          ],
          if (appearance.headwearType == HeadwearType.helmet) ...[
            const SizedBox(height: 16),
            Text(context.l10n.tr('sec_helmet_type'),
                style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            _EnumSelector<HelmetStyle>(
              values: HelmetStyle.values,
              selected: appearance.helmetStyle,
              label: (e) => context.l10n.tr('helmet_${e.name}'),
              onSelect: (e) => context.read<CharacterEditorBloc>().add(
                    UpdateAppearance(appearance.copyWith(helmetStyle: e)),
                  ),
            ),
          ],
          if (appearance.headwearType == HeadwearType.hat) ...[
            const SizedBox(height: 16),
            Text(context.l10n.tr('sec_hat_type'),
                style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            _EnumSelector<HatStyle>(
              values: HatStyle.values,
              selected: appearance.hatStyle,
              label: (e) => context.l10n.tr('hat_${e.name}'),
              onSelect: (e) => context.read<CharacterEditorBloc>().add(
                    UpdateAppearance(appearance.copyWith(hatStyle: e)),
                  ),
            ),
          ],
        ],
      ),
    );
  }

}

// ── Tab: Torso ──────────────────────────────────────────────────────────────

class _TorsoTab extends StatelessWidget {
  final CharacterAppearance appearance;
  const _TorsoTab({required this.appearance});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: AppSpacing.scrollContent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.tr('sec_torso_design'),
              style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          _EnumSelector<TorsoDesign>(
            values: TorsoDesign.values,
            selected: appearance.torso,
            label: (e) => context.l10n.tr('torso_${e.name}'),
            onSelect: (e) => context.read<CharacterEditorBloc>().add(
                  UpdateAppearance(appearance.copyWith(torso: e)),
                ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Text(context.l10n.tr('sec_cape'),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const Spacer(),
              Switch(
                value: appearance.hasCape,
                onChanged: (v) => context.read<CharacterEditorBloc>().add(
                      UpdateAppearance(appearance.copyWith(hasCape: v)),
                    ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(context.l10n.tr('sec_gloves'),
              style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          _EnumSelector<GloveType>(
            values: GloveType.values,
            selected: appearance.gloves,
            label: (e) => context.l10n.tr('glove_${e.name}'),
            onSelect: (e) => context.read<CharacterEditorBloc>().add(
                  UpdateAppearance(appearance.copyWith(gloves: e)),
                ),
          ),
        ],
      ),
    );
  }

}

// ── Tab: Legs ───────────────────────────────────────────────────────────────

class _LegsTab extends StatelessWidget {
  final CharacterAppearance appearance;
  const _LegsTab({required this.appearance});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: AppSpacing.scrollContent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.tr('sec_legs_design'),
              style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          _EnumSelector<LegDesign>(
            values: LegDesign.values,
            selected: appearance.legDesign,
            label: (e) => context.l10n.tr('legDesign_${e.name}'),
            onSelect: (e) => context.read<CharacterEditorBloc>().add(
                  UpdateAppearance(appearance.copyWith(legDesign: e)),
                ),
          ),
          const SizedBox(height: 16),
          Text(context.l10n.tr('sec_type'),
              style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          _EnumSelector<LegType>(
            values: LegType.values,
            selected: appearance.legType,
            label: (e) => context.l10n.tr('legType_${e.name}'),
            onSelect: (e) => context.read<CharacterEditorBloc>().add(
                  UpdateAppearance(appearance.copyWith(legType: e)),
                ),
          ),
          const SizedBox(height: 16),
          Text(context.l10n.tr('sec_shoes'),
              style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          _EnumSelector<ShoeType>(
            values: ShoeType.values,
            selected: appearance.shoes,
            label: (e) => context.l10n.tr('shoe_${e.name}'),
            onSelect: (e) => context.read<CharacterEditorBloc>().add(
                  UpdateAppearance(appearance.copyWith(shoes: e)),
                ),
          ),
        ],
      ),
    );
  }

}

// ── Tab: Accessories ────────────────────────────────────────────────────────

class _AccessoriesTab extends StatelessWidget {
  final CharacterAppearance appearance;
  const _AccessoriesTab({required this.appearance});

  static const _slotMeta = [
    ('Mano derecha', 'rightHand'),
    ('Mano izquierda', 'leftHand'),
    ('Espalda', 'back'),
    ('Hombros', 'shoulders'),
    ('Cintura', 'waist'),
    ('Cuello', 'neck'),
    ('Cara', 'face'),
    ('Pies', 'feet'),
  ];

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<WalletBloc, WalletState>(
      builder: (context, walletState) {
        final unlocked = walletState.wallet.unlockedParts.toSet();
        // Reacciona al modo de prueba en vivo (desbloquea todos los accesorios).
        return ValueListenableBuilder<bool>(
          valueListenable: TestMode.instance.enabled,
          builder: (context, __, ___) => ListView(
          padding: AppSpacing.scrollContent,
          children: _slotMeta.map((meta) {
            final field = meta.$2;
            final entries = catalogForSlot(field);
            final current = _getField(appearance.accessories, field);
            return _AccessorySlot(
              label: context.l10n.tr('slot_$field'),
              entries: entries,
              selected: current,
              unlockedParts: unlocked,
              coins: walletState.wallet.coins,
              onSelect: (id) {
                final updated = _setField(appearance.accessories, field, id);
                context.read<CharacterEditorBloc>().add(
                      UpdateAppearance(appearance.copyWith(accessories: updated)),
                    );
              },
              onUnlock: (entry) => _showUnlockDialog(
                context,
                entry: entry,
                coins: walletState.wallet.coins,
                onConfirm: () {
                  context.read<WalletBloc>().add(
                        UnlockPartEvent(partId: entry.id, cost: entry.coinCost),
                      );
                  final updated = _setField(appearance.accessories, field, entry.id);
                  context.read<CharacterEditorBloc>().add(
                        UpdateAppearance(appearance.copyWith(accessories: updated)),
                      );
                },
              ),
            );
          }).toList(),
          ),
        );
      },
    );
  }

  /// Diálogo para piezas premium (exclusivas): no se compran con monedas, se
  /// consiguen con gemas en la Tienda. Es un gancho de conversión: muestra el
  /// cosmético y lleva directo a la canjería de gemas.
  void _showPremiumDialog(BuildContext context, CatalogEntry entry) {
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('💎 ${context.l10n.tr('premium_title')}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.l10n.partName(entry),
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
            ),
            const SizedBox(height: 10),
            Text(
              context.l10n.tr('premium_body'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: Colors.black54),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.tr('cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFFD700),
              foregroundColor: Colors.black87,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () {
              Navigator.pop(context);
              context.pushNamed('gems');
            },
            child: Text(context.l10n.tr('premium_go_store'),
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  void _showUnlockDialog(
    BuildContext context, {
    required CatalogEntry entry,
    required int coins,
    required VoidCallback onConfirm,
  }) {
    // Premium = exclusivo de la Tienda: no se paga con monedas.
    if (entry.premium) {
      _showPremiumDialog(context, entry);
      return;
    }
    final canAfford = coins >= entry.coinCost;
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(context.l10n.trp('unlock_prefix', {
          'name': context.l10n.partName(entry),
        })),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _RarityBadge(rarity: entry.rarity),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text('🪙 ', style: TextStyle(fontSize: 18)),
                Text(
                  context.l10n.trp('coins_amount', {'n': entry.coinCost}),
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              context.l10n.trp('you_have_coins', {'n': coins}),
              style: TextStyle(
                color: canAfford ? Colors.black54 : Colors.red,
                fontSize: 13,
              ),
            ),
            if (!canAfford) ...[
              const SizedBox(height: 8),
              Text(
                context.l10n.tr('not_enough_coins'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.red, fontSize: 12),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.tr('cancel')),
          ),
          if (canAfford)
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFFD700),
                foregroundColor: Colors.black87,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () {
                Navigator.pop(context);
                onConfirm();
              },
              child: Text(context.l10n.tr('unlock_action'),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
        ],
      ),
    );
  }

  String? _getField(CharacterAccessories acc, String field) {
    if (field == 'rightHand') return acc.rightHand;
    if (field == 'leftHand') return acc.leftHand;
    if (field == 'back') return acc.back;
    if (field == 'shoulders') return acc.shoulders;
    if (field == 'waist') return acc.waist;
    if (field == 'neck') return acc.neck;
    if (field == 'face') return acc.face;
    if (field == 'feet') return acc.feet;
    return null;
  }

  CharacterAccessories _setField(
      CharacterAccessories acc, String field, String? value) {
    if (field == 'rightHand') return acc.copyWith(rightHand: value);
    if (field == 'leftHand') return acc.copyWith(leftHand: value);
    if (field == 'back') return acc.copyWith(back: value);
    if (field == 'shoulders') return acc.copyWith(shoulders: value);
    if (field == 'waist') return acc.copyWith(waist: value);
    if (field == 'neck') return acc.copyWith(neck: value);
    if (field == 'face') return acc.copyWith(face: value);
    if (field == 'feet') return acc.copyWith(feet: value);
    return acc;
  }
}

class _AccessorySlot extends StatelessWidget {
  final String label;
  final List<CatalogEntry> entries;
  final String? selected;
  final Set<String> unlockedParts;
  final int coins;
  final ValueChanged<String?> onSelect;
  final ValueChanged<CatalogEntry> onUnlock;

  const _AccessorySlot({
    required this.label,
    required this.entries,
    required this.selected,
    required this.unlockedParts,
    required this.coins,
    required this.onSelect,
    required this.onUnlock,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _OptionChip(
                label: context.l10n.tr('opt_none'),
                isSelected: selected == null,
                isLocked: false,
                onTap: () => onSelect(null),
              ),
              ...entries.map((entry) {
                final isAvailable = entry.isFree ||
                    unlockedParts.contains(entry.id) ||
                    TestMode.instance.isOn;
                return _OptionChip(
                  label: context.l10n.partName(entry),
                  isSelected: selected == entry.id,
                  isLocked: !isAvailable,
                  coinCost: (isAvailable || entry.premium) ? null : entry.coinCost,
                  rarity: entry.rarity,
                  isPremium: entry.premium,
                  onTap: () {
                    if (isAvailable) {
                      onSelect(selected == entry.id ? null : entry.id);
                    } else {
                      onUnlock(entry);
                    }
                  },
                );
              }),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}

class _OptionChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final bool isLocked;
  final int? coinCost;
  final AccessoryRarity? rarity;
  final bool isPremium;
  final VoidCallback onTap;

  const _OptionChip({
    required this.label,
    required this.isSelected,
    required this.isLocked,
    this.coinCost,
    this.rarity,
    this.isPremium = false,
    required this.onTap,
  });

  Color get _rarityColor {
    // Los premium se distinguen con dorado (exclusivos de la Tienda).
    if (isPremium) return const Color(0xFFFFD700);
    if (rarity == AccessoryRarity.legendary) return const Color(0xFFE67E22);
    if (rarity == AccessoryRarity.epic) return const Color(0xFF9B59B6);
    if (rarity == AccessoryRarity.rare) return const Color(0xFF4A90E2);
    return Colors.grey.shade400;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFFFFD700)
                : isLocked
                    ? const Color(0xFF141B2E)
                    : const Color(0xFF1B2438),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFFB8860B)
                  : isLocked
                      ? _rarityColor
                      : const Color(0xFF2E3A52),
              width: isLocked ? 1.5 : 2,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isLocked) ...[
                Icon(isPremium ? Icons.workspace_premium_rounded : Icons.lock_outline,
                    size: 12, color: _rarityColor),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  fontSize: 13,
                  color: isSelected
                      ? Colors.black
                      : isLocked
                          ? Colors.white38
                          : Colors.white70,
                ),
              ),
              if (isLocked && isPremium) ...[
                const SizedBox(width: 4),
                Text(
                  '💎',
                  style: TextStyle(fontSize: 11, color: _rarityColor),
                ),
              ] else if (isLocked && coinCost != null) ...[
                const SizedBox(width: 4),
                Text(
                  '🪙$coinCost',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _rarityColor,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RarityBadge extends StatelessWidget {
  final AccessoryRarity rarity;
  const _RarityBadge({required this.rarity});

  @override
  Widget build(BuildContext context) {
    final String label = context.l10n.rarity(rarity);
    final Color color;
    if (rarity == AccessoryRarity.legendary) {
      color = const Color(0xFFE67E22);
    } else if (rarity == AccessoryRarity.epic) {
      color = const Color(0xFF9B59B6);
    } else if (rarity == AccessoryRarity.rare) {
      color = const Color(0xFF4A90E2);
    } else {
      color = Colors.grey;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color, width: 1),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }
}

// ── Generic enum selector ────────────────────────────────────────────────────

class _EnumSelector<T> extends StatelessWidget {
  final List<T> values;
  final T? selected;
  final String Function(T) label;
  final ValueChanged<T> onSelect;

  const _EnumSelector({
    required this.values,
    required this.selected,
    required this.label,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: values.map((v) {
        final isSelected = v == selected;
        return GestureDetector(
          onTap: () => onSelect(v),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color:
                  isSelected ? const Color(0xFFFFD700) : const Color(0xFF1B2438),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isSelected
                    ? const Color(0xFFB8860B)
                    : const Color(0xFF2E3A52),
                width: isSelected ? 2 : 1.5,
              ),
            ),
            child: Text(
              label(v),
              style: TextStyle(
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                fontSize: 13,
                color: isSelected ? Colors.black : Colors.white70,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
