import 'dart:async';

import 'package:zcash_wallet/src/features/private_usd/models/railgun_models.dart';
import 'package:zcash_wallet/src/features/private_usd/services/private_usd_reverse_funding.dart';
import 'package:zcash_wallet/src/rust/api/private_usd.dart';

const _relayAdapt = '0x4025ee6512dbbda97049bcf5aa5d38c54af6be8a';

ApiFundingRequest testFundingRequest(int _) => ApiFundingRequest(
  amount: '25000000',
  railgunProxy: '0xeca1fb4b4c7b4ea4b2e1fb2bd8e1d1a6c1a0b5c4',
  token: '0x1c7d4b196cb0c7b01d743fbc6116a902379c7238',
  callsTo: const ['0xa', '0xb', '0xc'],
  callsData: const ['0x01', '0x02', '0x03'],
  relayAdapt: _relayAdapt,
  fee: '250000',
  alreadyFunded: false,
);

/// Completes a single proof when the test releases it.
class HeldReverseProof implements PrivateUsdReversePage {
  final proving = Completer<void>();
  final _proof = Completer<RailgunReverseTransaction>();

  void finish() => _proof.complete(
    RailgunReverseTransaction(
      to: _relayAdapt,
      data: '0x1234',
      value: BigInt.zero,
      cost: RailgunReverseCost(
        debit: BigInt.from(25313282),
        railgunFee: BigInt.from(63282),
      ),
    ),
  );

  @override
  Future<String> address(String accountUuid) async => '0zk1qyfake';

  @override
  Future<RailgunFees> fees(String accountUuid) async =>
      const RailgunFees(unshieldBasisPoints: 25);

  @override
  Future<RailgunReverseCost> reverseCost(
    String accountUuid,
    RailgunReverseCostRequest request,
  ) => throw UnimplementedError();

  @override
  Future<RailgunReverseTransaction> prepareReverse(
    String accountUuid,
    RailgunReverseRequest request,
  ) {
    proving.complete();
    return _proof.future;
  }
}
