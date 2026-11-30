@Tags(['mobile'])
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zcash_wallet/src/core/l10n/app_language.dart';
import 'package:zcash_wallet/src/core/theme/app_theme.dart';
import 'package:zcash_wallet/src/core/widgets/app_button.dart';
import 'package:zcash_wallet/src/features/private_usd/models/private_usd_record_key.dart';
import 'package:zcash_wallet/src/features/private_usd/providers/private_usd_available_provider.dart';
import 'package:zcash_wallet/src/features/private_usd/providers/private_usd_convert_provider.dart';
import 'package:zcash_wallet/src/features/private_usd/providers/private_usd_engine_provider.dart';
import 'package:zcash_wallet/src/features/private_usd/providers/private_usd_least_fee_provider.dart';
import 'package:zcash_wallet/src/features/private_usd/providers/railgun_engine_provider.dart';
import 'package:zcash_wallet/src/features/private_usd/screens/mobile/mobile_private_usd_reverse_conversion_screen.dart';
import 'package:zcash_wallet/src/features/private_usd/services/private_usd_spend_guard.dart';
import 'package:zcash_wallet/src/features/private_usd/services/private_usd_swap_backend.dart';
import 'package:zcash_wallet/src/features/private_usd/services/railgun_engine.dart';
import 'package:zcash_wallet/src/providers/account_provider.dart';
import 'package:zcash_wallet/src/providers/app_security_provider.dart';
import 'package:zcash_wallet/src/providers/privacy_mode_provider.dart';
import 'package:zcash_wallet/src/providers/sync_provider.dart';
import 'package:zcash_wallet/src/rust/api/private_usd.dart';
import 'package:zcash_wallet/widgetbook/private_usd_reverse_use_cases.dart';
import 'package:zcash_wallet/widgetbook/private_usd_use_cases.dart';

import '../../fakes/fake_sync_notifier.dart';
import '../../support/test_l10n.dart';
import 'support/fake_private_usd_backend.dart';
import 'support/held_reverse_proof.dart';

const _account = 'account-1';
const _path = PrivateUsdRoutePath(
  direction: PrivateUsdDirection.reverse,
  index: 9,
);

class _Account extends AccountNotifier {
  @override
  FutureOr<AccountState> build() => const AccountState(
    accounts: [
      AccountInfo(uuid: _account, name: 'Main', order: 0, zip32AccountIndex: 0),
    ],
    activeAccountUuid: _account,
  );

  @override
  Future<Uint8List?> getMnemonicBytesForAccount(String uuid) async {
    expect(uuid, _account);
    return Uint8List(32);
  }
}

// Only the backend survives across app launches. Confirmation and the
// service's reply can arrive independently of a user's taps.
class _Backend extends FakePrivateUsdBackend {
  _Backend() : super(records: {}) {
    save(ApiReversePhase.awaitingFunding);
    onFundingRequest = testFundingRequest;
    onSubmitFunding = (_, _) => save(ApiReversePhase.sendingUsdc);
  }

  final readyReply = Completer<void>();
  int authorizations = 0;
  bool depositConfirmed = false;

  ApiReverseRecord save(ApiReversePhase phase) {
    final record = previewPrivateUsdReverseRecord(
      index: _path.index,
      phase: phase,
    );
    reverse[_account] = [record];
    return record;
  }

  @override
  Future<ApiReverseAdvance> reverseAdvance(
    String accountUuid,
    PrivateUsdSecretReader secret, {
    required int opId,
    required int index,
  }) async {
    final saved = reverse[accountUuid]!.single;
    expect(index, saved.index);
    final record =
        saved.phase == ApiReversePhase.sendingUsdc && depositConfirmed
        ? save(ApiReversePhase.awaitingReady)
        : saved;
    return ApiReverseAdvance(
      record: record,
      nextPollMs: 5000,
      needsYou: record.awaitingUser,
    );
  }

  @override
  Future<ApiReverseRecord> reverseAuthorizeReady(
    String accountUuid,
    PrivateUsdSecretReader secret, {
    required int opId,
    required int index,
  }) async {
    expect(accountUuid, _account);
    expect(index, _path.index);
    expect(reverse[accountUuid]!.single.phase, ApiReversePhase.awaitingReady);
    authorizations++;
    await readyReply.future;
    return save(ApiReversePhase.settling);
  }
}

void main() {
  for (final (offsetMs, shouldAuthorize) in [
    (-1, true),
    (0, false),
    (1, false),
  ]) {
    testWidgets(
      'reverse swap after a lock and two relaunches, settlement tap at the 120-second cutoff offset ${offsetMs}ms',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(430, 1800);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);

        final backend = _Backend();
        var now = previewPrivateUsdNow;
        late ProviderContainer wallet;
        late HeldReverseProof page;
        Future<void> open() async {
          page = HeldReverseProof();
          wallet = ProviderContainer(
            overrides: [
              accountProvider.overrideWith(_Account.new),
              syncProvider.overrideWith(FakeSyncNotifier.new),
              appSecurityProvider.overrideWithBuild(
                (_, _) => const AppSecurityState(
                  isPasswordConfigured: true,
                  isUnlocked: true,
                ),
              ),
              privacyModeProvider.overrideWithBuild((_, _) => false),
              privateUsdSwapBackendProvider.overrideWithValue(backend),
              privateUsdCurrentDeploymentProvider.overrideWithValue(null),
              privateUsdBridgeAvailableProvider.overrideWithValue(true),
              privateUsdDepositsEnabledProvider.overrideWithValue(false),
              privateUsdLeastFeeZatProvider.overrideWithValue(
                BigInt.from(10000),
              ),
              privateUsdConvertClockProvider.overrideWithValue(() => now),
              privateUsdReversePageProvider.overrideWithValue(page),
              privateUsdSpendGuardProvider.overrideWith((ref) {
                final guard = PrivateUsdSpendGuard();
                ref.onDispose(guard.dispose);
                return guard;
              }),
              railgunEngineStateProvider.overrideWithBuild(
                (_, _) => const RailgunEngineState(),
              ),
            ],
          );
          await wallet.read(accountProvider.future);
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: wallet,
              child: MaterialApp(
                localizationsDelegates: appLocalizationsDelegates,
                home: AppTheme(
                  data: AppThemeData.dark,
                  child: const MobilePrivateUsdReverseConversionScreen(
                    path: _path,
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          await tester.pump();
        }

        Future<void> close() async {
          await tester.pumpWidget(const SizedBox.shrink());
          wallet.dispose();
          await tester.pump();
        }

        final action = find.byKey(
          const ValueKey('mobile_private_usd_progress_action'),
        );
        final pay = find.text(testL10n.privateUsdReversePay(r'$25.31'));
        await open();
        expect(pay, findsOneWidget);
        await tester.tap(action);
        await tester.tap(action);
        await tester.pump();
        expect(page.proving.isCompleted, isTrue);
        expect(backend.fundingRequests, 1);
        wallet.read(appSecurityProvider.notifier).lock();
        await tester.pump();
        page.finish();
        await tester.pump();
        expect(backend.submitted, isEmpty);
        await close();

        await open();
        expect(pay, findsOneWidget);
        expect(backend.fundingRequests, 1, reason: 'reopening does not pay');
        await tester.tap(action);
        await tester.pump();
        expect(page.proving.isCompleted, isTrue);
        page.finish();
        await tester.pump();
        expect(backend.submitted, hasLength(1));
        expect(backend.submitted.single.debit, '25313282');
        await close();

        backend.depositConfirmed = true;
        final saved = backend.reverse[_account]!.single;
        final cutoff = DateTime.fromMillisecondsSinceEpoch(
          saved.readyDeadline * 1000,
        ).subtract(const Duration(seconds: 120));
        now = cutoff.subtract(const Duration(seconds: 1));
        await open();
        await tester.pump(const Duration(seconds: 10));
        expect(
          find.descendant(
            of: action,
            matching: find.text(testL10n.privateUsdReverseReady),
          ),
          findsOneWidget,
        );
        expect(backend.authorizations, 0);
        expect(tester.widget<AppButton>(action).onPressed, isNotNull);
        // The frame still offers settlement. Time moves before the tap,
        // without a timer tick that would let the screen redraw.
        now = cutoff.add(Duration(milliseconds: offsetMs));
        await tester.tap(action);
        await tester.tap(action);
        await tester.pump();
        if (shouldAuthorize) {
          expect(backend.authorizations, 1);
          backend.readyReply.complete();
          await tester.pump();
          await tester.pump();
          expect(action, findsNothing);
          expect(
            backend.reverse[_account]!.single.phase,
            ApiReversePhase.settling,
          );
        } else {
          expect(backend.authorizations, 0);
          await tester.pump(const Duration(seconds: 5));
          expect(tester.widget<AppButton>(action).onPressed, isNull);
          expect(
            backend.reverse[_account]!.single.phase,
            ApiReversePhase.awaitingReady,
          );
        }
        expect(backend.submitted, hasLength(1));
        expect(backend.fundingRequests, 2);
        await close();
      },
    );
  }
}
