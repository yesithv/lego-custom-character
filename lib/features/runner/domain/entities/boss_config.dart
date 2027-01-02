import 'package:flutter/material.dart';

/// Tipos de ataque del jefe. Cada uno se contrarresta con un control existente:
/// - [projectile]: ocupa dos carriles y deja libre un extremo → moverse hacia
///   ese lado (o saltar)
/// - [shockwave]: onda baja a lo ancho de la pista → saltar
/// - [sweep]: barrido alto a lo ancho de la pista → deslizarse
enum BossAttackKind { projectile, shockwave, sweep }

class BossConfig {
  final String name;
  final String emoji;
  final Color primary;
  final Color secondary;
  final Color attackColor;

  const BossConfig({
    required this.name,
    required this.emoji,
    required this.primary,
    required this.secondary,
    required this.attackColor,
  });
}

const bossConfigs = <String, BossConfig>{
  'brix_city': BossConfig(
    name: 'Capataz Demoledor',
    emoji: '🏗️',
    primary: Color(0xFFF57C00),
    secondary: Color(0xFFFFD700),
    attackColor: Color(0xFF616161),
  ),
  'medieval': BossConfig(
    name: 'Dragón Oscuro',
    emoji: '🐉',
    primary: Color(0xFF2F4538),
    secondary: Color(0xFFC62828),
    attackColor: Color(0xFFFF6F00),
  ),
  'galaxy': BossConfig(
    name: 'Overlord Zenth',
    emoji: '👾',
    primary: Color(0xFF5E4B8B),
    secondary: Color(0xFF00FFFF),
    attackColor: Color(0xFF00E5FF),
  ),
  'jungle': BossConfig(
    name: 'Gran Gorila',
    emoji: '🦍',
    primary: Color(0xFF4E342E),
    secondary: Color(0xFFD7B899),
    attackColor: Color(0xFF795548),
  ),
  'dark_city': BossConfig(
    name: 'Señor Sombra',
    emoji: '🦹',
    primary: Color(0xFF2D2D4E),
    secondary: Color(0xFFE94560),
    attackColor: Color(0xFF9C27B0),
  ),
  'ocean': BossConfig(
    name: 'Kraken Abisal',
    emoji: '🐙',
    primary: Color(0xFF6A1B9A),
    secondary: Color(0xFF00FFCC),
    attackColor: Color(0xFF0099CC),
  ),
  'tundra': BossConfig(
    name: 'Yeti Glacial',
    emoji: '❄️',
    primary: Color(0xFFF5F9FF),
    secondary: Color(0xFF81C7E8),
    attackColor: Color(0xFFE1F5FE),
  ),
  'robot_city': BossConfig(
    name: 'Mega-Bot X9',
    emoji: '🤖',
    primary: Color(0xFF546E7A),
    secondary: Color(0xFF00FF41),
    attackColor: Color(0xFFFF1744),
  ),
};

BossConfig bossFor(String worldId) =>
    bossConfigs[worldId] ?? bossConfigs['brix_city']!;
