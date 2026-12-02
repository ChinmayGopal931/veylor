import 'package:flutter/widgets.dart';

import '../../../swap/domain/swap_asset.dart';
import '../../../swap/widgets/swap_asset_icon.dart';

/// The USDC token. Shielded funds carry Railgun's badge.
class PrivateUsdLogo extends StatelessWidget {
  const PrivateUsdLogo({this.size = 32, this.publicPayout = false, super.key});

  /// The token's side; the badge overhangs it a little.
  final double size;
  final bool publicPayout;

  static const tokenAsset = 'assets/swap/tokens/usdc.webp';
  static const badgeAsset = 'assets/private_usd/railgun_badge.webp';

  @override
  Widget build(BuildContext context) {
    if (publicPayout) {
      return SwapAssetIcon(
        asset: SwapAsset.usdc,
        size: size,
        showChainBadge: false,
      );
    }
    // A 14 dp badge on a 32 dp token, 2 dp past its bottom right.
    final badge = size * 14 / 32;
    final overhang = size * 2 / 32;
    return SizedBox.square(
      key: const ValueKey('private_usd_logo'),
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Image.asset(tokenAsset, excludeFromSemantics: true),
          ),
          Positioned(
            right: -overhang,
            bottom: -overhang,
            width: badge,
            height: badge,
            child: Image.asset(badgeAsset, excludeFromSemantics: true),
          ),
        ],
      ),
    );
  }
}

/// A bridge header uses the payout's USDC icon or the other asset's default.
Widget? privateUsdHeaderIcon(SwapAsset asset, {bool publicPayout = false}) =>
    asset == SwapAsset.usdc ? PrivateUsdLogo(publicPayout: publicPayout) : null;
