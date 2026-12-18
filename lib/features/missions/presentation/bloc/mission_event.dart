import 'package:equatable/equatable.dart';

import '../../domain/entities/mission.dart';

sealed class MissionEvent extends Equatable {
  const MissionEvent();
  @override
  List<Object?> get props => [];
}

class LoadMissions extends MissionEvent {
  const LoadMissions();
}

class AdvanceMissionsEvent extends MissionEvent {
  final MissionRunData data;

  /// Se llama con las misiones que ESTE evento completó (vacío si ninguna).
  /// Permite cobrar las recompensas de una carrera concreta aunque quien la
  /// envió ya no escuche el estado (p. ej. la página del runner se cerró
  /// justo al terminar). No forma parte de la igualdad del evento.
  final void Function(List<Mission> completed)? onCompleted;

  const AdvanceMissionsEvent(this.data, {this.onCompleted});
  @override
  List<Object?> get props => [data];
}

class RefreshMissionsEvent extends MissionEvent {
  const RefreshMissionsEvent();
}
