import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zcash_wallet/src/features/private_usd/models/private_usd_record_key.dart';
import 'package:zcash_wallet/src/features/private_usd/services/private_usd_engine.dart';
import 'package:zcash_wallet/src/features/private_usd/services/private_usd_reverse_funding.dart';
import 'package:zcash_wallet/src/features/private_usd/services/private_usd_spend_guard.dart';
import 'package:zcash_wallet/src/rust/api/private_usd.dart';
import 'package:zcash_wallet/widgetbook/private_usd_reverse_use_cases.dart';

import 'support/fake_private_usd_backend.dart';
import 'support/held_reverse_proof.dart';

const _key = PrivateUsdRecordKey(
  accountUuid: 'account-1',
  direction: PrivateUsdDirection.reverse,
  index: 9,
);

/// The funding (plan reference §5.11 R4–R6) over a scripted backend: the
/// app's foreground and lock state are the test's to flip.
class _Harness {
  _Harness() {
    backend.onFundingRequest = testFundingRequest;
    backend.onSubmitFunding = (index, _) => previewPrivateUsdReverseRecord(
      index: index,
      phase: ApiReversePhase.sendingUsdc,
    );
    engine = PrivateUsdEngine(
      backend: backend,
      readMnemonic: (_) async => Uint8List.fromList(List.filled(64, 7)),
      allowed: () => foreground && !locked,
    );
    funding = PrivateUsdReverseFunding(
      engine: engine,
      page: page,
      guard: PrivateUsdSpendGuard(),
    );
  }

  final backend = FakePrivateUsdBackend(records: {});
  final page = HeldReverseProof();
  late final PrivateUsdEngine engine;
  late final PrivateUsdReverseFunding funding;
  var foreground = true;
  var locked = false;

  /// Starts a funding and waits until the page proves it.
  Future<Future<PrivateUsdFundingResult>> proving() async {
    final outcome = funding.fund(_key);
    await page.proving.future;
    expect(funding.states.value[_key]?.stage, PrivateUsdFundingStage.proving);
    return outcome;
  }

  /// The proof finished: nothing reached Rust's submit, nothing is shown.
  Future<void> expectDropped(Future<PrivateUsdFundingResult> outcome) async {
    page.finish();
    expect(await outcome, PrivateUsdFundingResult.dropped);
    expect(backend.fundingRequests, 1);
    expect(backend.submitted, isEmpty, reason: 'a late proof was submitted');
    expect(funding.states.value[_key], isNull);
  }
}

void main() {
  test('a proof that finishes in the foreground is submitted once', () async {
    final harness = _Harness();
    final outcome = await harness.proving();
    harness.page.finish();
    expect(await outcome, PrivateUsdFundingResult.submitted);
    expect(harness.backend.submitted, hasLength(1));
    expect(harness.backend.submitted.single.debit, '25313282');
  });

  test('a proof that finishes after a lock is dropped', () async {
    final harness = _Harness();
    final outcome = await harness.proving();
    harness.locked = true;
    await harness.engine.pause(PrivateUsdPauseReason.lock);
    await harness.expectDropped(outcome);
    // The lock also dropped the request Rust held for the submit.
    expect(harness.backend.sessionClears, 1);
  });

  test('a proof that finishes in the background is dropped', () async {
    final harness = _Harness();
    final outcome = await harness.proving();
    harness.foreground = false;
    await harness.engine.pause(PrivateUsdPauseReason.background);
    await harness.expectDropped(outcome);
  });

  test(
    'a proof that outlives a pause is dropped even back in the foreground',
    () async {
      final harness = _Harness();
      final outcome = await harness.proving();
      harness.foreground = false;
      await harness.engine.pause(PrivateUsdPauseReason.background);
      harness.foreground = true;
      harness.engine.start(resuming: true);
      expect(harness.engine.canRun, isTrue);
      await harness.expectDropped(outcome);
    },
  );
}
