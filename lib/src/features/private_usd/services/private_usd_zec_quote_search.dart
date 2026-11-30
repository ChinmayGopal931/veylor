import '../../../rust/api/private_usd.dart' as rust;
import '../models/private_usd_fees.dart';

/// An offer the wallet can pay now: the maker's quote for [requestedUnits],
/// its deposit, the maker's open fee where it asks one, and the network fees
/// on them.
class PrivateUsdZecQuote {
  const PrivateUsdZecQuote({required this.quote, required this.requestedUnits});

  final rust.ApiForwardQuote quote;

  /// What was asked for, in USDC base units: asked for again first when
  /// this quote runs out.
  final int requestedUnits;

  int get index => quote.index;
  BigInt get depositZat => quote.depositZat;

  /// The maker asks a fee before it opens the swap, paid apart from the
  /// deposit and never refunded.
  bool get asksOpenFee => quote.openFeeZat != null;

  /// That fee; zero where the maker asks none.
  BigInt get openFeeZat => quote.openFeeZat ?? BigInt.zero;

  /// The Zcash network fees: the deposit's, and the open fee payment's.
  BigInt get feeZat =>
      quote.depositFeeZat! + (quote.openFeeNetworkZat ?? BigInt.zero);

  /// What it costs in all: the deposit, the open fee and their network fees.
  BigInt get totalZat => depositZat + feeZat + openFeeZat;

  /// The most the deposit may cost, as accept takes it.
  BigInt get maxTotalZat => quote.maxTotalZat!;

  /// The dollars that arrive, in USDC base units (never a `double`).
  BigInt get receives => BigInt.parse(quote.receives);
  BigInt get relayerFee => BigInt.parse(quote.relayerFee);
  BigInt? get networkCost => switch (quote.networkCost) {
    final cost? => BigInt.parse(cost),
    null => null,
  };

  DateTime get expiresAt =>
      DateTime.fromMillisecondsSinceEpoch(quote.expiresAt * 1000);

  /// Where it asks an open fee, when Rust stops paying it: the least life
  /// the fee needs to be mined in time before [expiresAt].
  DateTime? get openFeePayBy => switch (quote.openFeePayBy) {
    final payBy? => DateTime.fromMillisecondsSinceEpoch(payBy * 1000),
    null => null,
  };
}

/// No quote fits the entered ZEC: still too dear after every refinement.
class PrivateUsdNoQuoteFitsException implements Exception {
  const PrivateUsdNoQuoteFitsException();

  @override
  String toString() => 'No quote fits the entered ZEC amount.'; // l10n-ignore: exception text
}

/// The entered ZEC buys a swap size the maker does not quote: less than its
/// smallest ([tooLittle]), or more than its largest. [units] is that edge,
/// [receives] what a swap of it delivers, and [zat], at the latest price,
/// the least ZEC that buys the smallest or the most that buys no more than
/// the largest.
class PrivateUsdZecOutOfRangeException implements Exception {
  const PrivateUsdZecOutOfRangeException({
    required this.tooLittle,
    required this.units,
    required this.zat,
    required this.receives,
  });

  final bool tooLittle;
  final int units;
  final BigInt zat;
  final BigInt receives;

  @override
  String toString() => 'The entered ZEC is outside the swap sizes.'; // l10n-ignore: exception text
}

/// Finds the dearest quote whose deposit and network fee fit a ZEC total,
/// within the swap sizes the maker quotes, [minUnits] to [maxUnits].
///
/// Every quote spends a swap index, so the latest quote prices the next
/// while it holds, and an amount usually takes one: a search makes at most
/// a price probe of the smallest swap and [maxQuotes] quotes, and none for a
/// size the maker would refuse. Amounts are integers throughout: zatoshi
/// and USDC base units, never a `double`.
class PrivateUsdZecQuoteSearch {
  PrivateUsdZecQuoteSearch(
    this._quote, {
    required this.minUnits,
    required this.maxUnits,
    required this.railgunFeeBps,
    int Function()? nowSeconds,
    BigInt Function()? leastFeeZat,
  }) : _nowSeconds =
           nowSeconds ?? (() => DateTime.now().millisecondsSinceEpoch ~/ 1000),
       _leastFeeZat = leastFeeZat ?? (() => kPrivateUsdPreNu7LeastFeeZat);

  final Future<rust.ApiForwardQuote> Function(int units) _quote;
  final int Function() _nowSeconds;

  /// ZIP 317's least fee, assumed while a quote's own fee is not known.
  final BigInt Function() _leastFeeZat;
  rust.ApiForwardQuote? _latest;

  /// The least and the most one swap may be, in USDC base units. A quote of
  /// the least prices the next while no quote holds: its network cost is
  /// the fixed part of every price, so the price comes out to the zatoshi.
  final int minUnits;
  final int maxUnits;

  /// Railgun's shield fee, which comes off what a swap delivers.
  final int railgunFeeBps;

  static const maxQuotes = 3;

  /// The dearest quote within [totalZat]; [requestedUnits] goes first when
  /// a quote for it just ran out. With [most], a total that buys more than
  /// the largest swap is quoted for the largest. A maker's refusal is its
  /// own error.
  Future<PrivateUsdZecQuote> quote(
    BigInt totalZat, {
    int? requestedUnits,
    bool most = false,
  }) async {
    var units = requestedUnits ?? await _firstUnits(totalZat, most: most);
    for (var attempt = 0; attempt < maxQuotes; attempt++) {
      final quote = await _quote(units);
      _latest = quote;
      final payable = _payable(quote, units);
      if (payable.totalZat <= totalZat) return payable;
      units = _sized(
        _unitsFor(totalZat, quote, _leastFeeZat(), lessThan: units),
        quote,
      );
    }
    throw const PrivateUsdNoQuoteFitsException();
  }

  // What [totalZat] buys at the latest quote's price, or a probe's.
  Future<int> _firstUnits(BigInt totalZat, {required bool most}) async {
    final basis = await _basis();
    return _sized(
      _unitsFor(totalZat, basis, _leastFeeZat()),
      basis,
      most: most,
    );
  }

  // The latest quote while it holds; otherwise one for the smallest swap.
  Future<rust.ApiForwardQuote> _basis() async {
    final latest = _latest;
    if (latest != null && latest.expiresAt > _nowSeconds()) return latest;
    return _latest = await _quote(minUnits);
  }

  // [units] as a swap size the maker quotes: with [most], more is the
  // largest; otherwise a size outside them is refused, with what buys the
  // edge at [basis]'s price, before any quote is asked for it.
  int _sized(BigInt units, rust.ApiForwardQuote basis, {bool most = false}) {
    if (units > BigInt.from(maxUnits)) {
      if (most) return maxUnits;
      throw PrivateUsdZecOutOfRangeException(
        tooLittle: false,
        units: maxUnits,
        zat: _zatFor(maxUnits + 1, basis) - BigInt.one,
        receives: _receives(maxUnits, basis),
      );
    }
    if (units < BigInt.from(minUnits)) {
      throw PrivateUsdZecOutOfRangeException(
        tooLittle: true,
        units: minUnits,
        zat: _zatFor(minUnits, basis),
        receives: _receives(minUnits, basis),
      );
    }
    return units.toInt();
  }

  // What [basis]'s price buys with [totalZat], less [basis]'s fee or the
  // least one there is, and its open fee with that payment's network fee
  // where it asks one. A deposit pays the maker's network cost on top of
  // the amount, at the same price.
  static BigInt _unitsFor(
    BigInt totalZat,
    rust.ApiForwardQuote basis,
    BigInt leastFeeZat, {
    int? lessThan,
  }) {
    if (basis.depositZat <= BigInt.zero) {
      throw const PrivateUsdNoQuoteFitsException();
    }
    final (amount, cost) = _priced(basis);
    var depositZat = totalZat - _feesZat(basis, leastFeeZat);
    if (depositZat < BigInt.zero) depositZat = BigInt.zero;
    var priced = depositZat * (amount + cost) ~/ basis.depositZat - cost;
    if (lessThan != null) {
      final below = BigInt.from(lessThan) - BigInt.one;
      if (below < priced) priced = below;
    }
    return priced;
  }

  // The least total that [_unitsFor] prices at [units] or more.
  BigInt _zatFor(int units, rust.ApiForwardQuote basis) {
    final (amount, cost) = _priced(basis);
    final depositZat =
        ((BigInt.from(units) + cost) * basis.depositZat +
            amount +
            cost -
            BigInt.one) ~/
        (amount + cost);
    return depositZat + _feesZat(basis, _leastFeeZat());
  }

  // What a swap of [units] delivers, less the relayer's fee at [basis] and
  // Railgun's, as Rust works out a quote's.
  BigInt _receives(int units, rust.ApiForwardQuote basis) {
    final paid = BigInt.from(units) - BigInt.parse(basis.relayerFee);
    if (paid <= BigInt.zero) return BigInt.zero;
    return paid - paid * BigInt.from(railgunFeeBps) ~/ BigInt.from(10000);
  }

  // [basis]'s amount and the maker's network cost on top of it.
  static (BigInt, BigInt) _priced(rust.ApiForwardQuote basis) => (
    BigInt.parse(basis.amount),
    basis.networkCost == null ? BigInt.zero : BigInt.parse(basis.networkCost!),
  );

  // The fees a total pays beside the deposit: its network fee, or the least
  // one there is, and the open fee with its payment's network fee where
  // [basis] asks one.
  static BigInt _feesZat(rust.ApiForwardQuote basis, BigInt leastFeeZat) {
    final openFee = basis.openFeeZat == null
        ? BigInt.zero
        : basis.openFeeZat! + (basis.openFeeNetworkZat ?? leastFeeZat);
    return (basis.depositFeeZat ?? leastFeeZat) + openFee;
  }

  static PrivateUsdZecQuote _payable(rust.ApiForwardQuote quote, int units) {
    // An open fee no one transaction can pay leaves the deposit unpaid too.
    final feeUnpayable =
        quote.openFeeZat != null && quote.openFeeNetworkZat == null;
    if (quote.depositFeeZat == null ||
        quote.maxTotalZat == null ||
        feeUnpayable) {
      throw const rust.ApiPrivateUsdError(
        code: rust.ApiPrivateUsdErrorCode.depositUnpayable,
        message: 'no fee estimate for the deposit',
      );
    }
    return PrivateUsdZecQuote(quote: quote, requestedUnits: units);
  }
}
