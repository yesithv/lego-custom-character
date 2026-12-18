import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/usecases/claim_daily_roulette.dart';
import '../../domain/usecases/earn_coins.dart';
import '../../domain/usecases/open_chest.dart';
import '../../domain/usecases/record_run.dart';
import '../../domain/usecases/unlock_part.dart';
import '../../domain/repositories/wallet_repository.dart';
import 'wallet_event.dart';
import 'wallet_state.dart';

/// Procesa los eventos de uno en uno y en orden de llegada (como `sequential`
/// de bloc_concurrency, sin añadir la dependencia). Con el modo concurrente por
/// defecto, un handler lento podía emitir un saldo viejo DESPUÉS de uno más
/// reciente (p. ej. ganar y gastar casi a la vez) y la UI mostraba mal el saldo.
EventTransformer<WalletEvent> _sequential() =>
    (events, mapper) => events.asyncExpand(mapper);

class WalletBloc extends Bloc<WalletEvent, WalletState> {
  final WalletRepository repository;
  final EarnCoins earnCoins;
  final ClaimDailyRoulette claimDailyRoulette;
  final OpenChest openChest;
  final RecordRun recordRun;
  final UnlockPart unlockPart;

  WalletBloc({
    required this.repository,
    required this.earnCoins,
    required this.claimDailyRoulette,
    required this.openChest,
    required this.recordRun,
    required this.unlockPart,
  }) : super(const WalletState()) {
    // Un único handler para todo el evento sellado: así el orden se garantiza
    // ENTRE tipos distintos (un transformer por `on<Tipo>` solo serializa los
    // eventos de ese mismo tipo).
    on<WalletEvent>(
      (event, emit) => switch (event) {
        LoadWallet() => _onLoad(event, emit),
        EarnCoinsEvent() => _onEarnCoins(event, emit),
        SpendCoinsEvent() => _onSpendCoins(event, emit),
        ClaimRouletteEvent() => _onClaimRoulette(event, emit),
        OpenChestEvent() => _onOpenChest(event, emit),
        RecordRunEvent() => _onRecordRun(event, emit),
        UnlockPartEvent() => _onUnlockPart(event, emit),
      },
      transformer: _sequential(),
    );
  }

  Future<void> _onLoad(LoadWallet _, Emitter<WalletState> emit) async {
    emit(state.copyWith(status: WalletStatus.loading));
    final wallet = await repository.getWallet();
    emit(state.copyWith(status: WalletStatus.ready, wallet: wallet));
  }

  Future<void> _onEarnCoins(
      EarnCoinsEvent event, Emitter<WalletState> emit) async {
    final wallet = await earnCoins(event.amount);
    emit(state.copyWith(wallet: wallet));
  }

  Future<void> _onSpendCoins(
      SpendCoinsEvent event, Emitter<WalletState> emit) async {
    final wallet = await repository.spendCoins(event.amount);
    emit(state.copyWith(wallet: wallet));
  }

  Future<void> _onClaimRoulette(
      ClaimRouletteEvent _, Emitter<WalletState> emit) async {
    emit(state.copyWith(status: WalletStatus.claiming));
    final result = await claimDailyRoulette();
    if (result.alreadyClaimed) {
      emit(state.copyWith(status: WalletStatus.ready));
      return;
    }
    emit(state.copyWith(
      status: WalletStatus.ready,
      wallet: result.wallet,
      lastReward: result.reward,
      showRewardDialog: true,
    ));
  }

  Future<void> _onOpenChest(
      OpenChestEvent event, Emitter<WalletState> emit) async {
    emit(state.copyWith(status: WalletStatus.chestOpening));
    final result = await openChest(isVip: event.isVip);
    emit(state.copyWith(
      status: WalletStatus.ready,
      wallet: result.wallet,
      lastReward: result.reward,
      showRewardDialog: true,
    ));
  }

  Future<void> _onRecordRun(
      RecordRunEvent event, Emitter<WalletState> emit) async {
    final wallet = await recordRun(event.coinsEarned);
    emit(state.copyWith(wallet: wallet));
  }

  Future<void> _onUnlockPart(
      UnlockPartEvent event, Emitter<WalletState> emit) async {
    final result = await unlockPart(event.partId, event.cost);
    if (result.success) emit(state.copyWith(wallet: result.wallet));
  }
}
