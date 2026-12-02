use serde::{Deserialize, Serialize};
use zecswap_railgun::{Receiver, ShieldNote};

use super::abi::{address_word, keccak, uint_word};
use super::deployment::{deployment, Deployment, MULTICALL3};
use super::deposits::eip55;
use super::keys::SwapKeyContext;
use super::models::{Address, Amount, PayoutTarget, RelayerTerms, SwapNote};
use super::{fail, ErrorCode, PrivateUsdError, Result};

/// The sender always owns the swap authorization and its ZEC refund. This
/// destination controls only the dollar payout. Older records paid this wallet.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub(crate) enum ForwardDestination {
    #[default]
    Own,
    Shielded(String),
    Public(Address),
}

impl ForwardDestination {
    pub(crate) fn parse(
        input: Option<&str>,
        pins: &Deployment,
        keys: &SwapKeyContext,
    ) -> Result<Self> {
        let Some(input) = input else {
            return Ok(Self::Own);
        };
        let invalid =
            || PrivateUsdError::new(ErrorCode::InvalidDestination, "invalid payout address");
        if input.starts_with("0zk") {
            let receiver = Receiver::from_address(input, pins.chain_id).map_err(|_| invalid())?;
            if receiver == keys.railgun_keys()?.receiver() {
                return Ok(Self::Own);
            }
            return Ok(Self::Shielded(input.to_owned()));
        }
        let address = Address::parse(input).ok_or_else(invalid)?;
        let mixed = input[2..].bytes().any(|b| b.is_ascii_uppercase())
            && input[2..].bytes().any(|b| b.is_ascii_lowercase());
        if mixed && input != eip55(&address.0) {
            return Err(invalid());
        }
        require_public_recipient(pins, &address.0)?;
        Ok(Self::Public(address))
    }

    pub(crate) fn is_own(&self) -> bool {
        matches!(self, Self::Own)
    }

    pub(crate) fn address(&self) -> Option<String> {
        match self {
            Self::Own => None,
            Self::Shielded(to) => Some(to.clone()),
            Self::Public(to) => Some(eip55(&to.0)),
        }
    }

    pub(crate) fn public(&self) -> Option<Address> {
        match self {
            Self::Public(to) => Some(*to),
            _ => None,
        }
    }

    pub(crate) fn note(&self, keys: &SwapKeyContext, index: u32) -> Result<Option<ShieldNote>> {
        match self {
            Self::Own => keys.note(index).map(Some),
            Self::Shielded(to) => {
                let chain = deployment(keys.network()).chain_id;
                let receiver = Receiver::from_address(to, chain).map_err(|_| {
                    PrivateUsdError::new(ErrorCode::InvalidDestination, "invalid Railgun recipient")
                })?;
                receiver
                    .note(&keys.user_keys(index)?.note_entropy)
                    .map(Some)
                    .map_err(|_| {
                        PrivateUsdError::new(
                            ErrorCode::InvalidDestination,
                            "unusable Railgun recipient",
                        )
                    })
            }
            Self::Public(_) => Ok(None),
        }
    }

    pub(crate) fn commitment(&self, keys: &SwapKeyContext, index: u32) -> Result<Option<[u8; 32]>> {
        Ok(self.note(keys, index)?.map(|note| note.commitment()))
    }

    pub(crate) fn target(&self, keys: &SwapKeyContext, index: u32) -> Result<PayoutTarget> {
        if let Self::Public(to) = self {
            // An older build may have saved this recipient before it was reserved.
            require_public_recipient(deployment(keys.network()), &to.0)?;
            return Ok(PayoutTarget::To(*to));
        }
        self.note(keys, index)?
            .as_ref()
            .map(|note| PayoutTarget::Note(SwapNote::from(note)))
            .ok_or_else(|| PrivateUsdError::new(ErrorCode::Mismatch, "missing shield note"))
    }

    pub(crate) fn fee(&self, terms: &RelayerTerms) -> Result<(Amount, Option<u64>)> {
        if let Self::Public(_) = self {
            let Some(offered) = terms.public_payout() else {
                return fail(
                    ErrorCode::PublicPayoutUnavailable,
                    "relayer does not offer public payouts",
                );
            };
            return Ok((offered.fee, offered.fee_expires_at));
        }
        Ok((terms.fee, terms.fee_expires_at))
    }

    pub(crate) fn receives(&self, amount: Amount, fee: Amount) -> Amount {
        match self {
            Self::Public(_) => Amount(amount.0.saturating_sub(fee.0)),
            _ => super::swap::payout_after_fees(amount, fee),
        }
    }
}

/// These pinned contracts cannot receive a bridge on the recipient's behalf.
pub(super) fn require_public_recipient(pins: &Deployment, to: &[u8; 20]) -> Result<()> {
    if [
        [0; 20],
        pins.token,
        pins.railgun_proxy,
        pins.relay_adapt,
        MULTICALL3,
    ]
    .contains(to)
        || pins.settles_on(to)
        || pins.retired_contracts.contains(to)
        || pins.usd_tokens.iter().any(|token| token.address == *to)
        || pins
            .deposits
            .is_some_and(|pin| pin.contract == *to || pin.multicall == *to)
    {
        return fail(ErrorCode::InvalidDestination, "reserved payout address");
    }
    Ok(())
}

impl PayoutTarget {
    pub(crate) fn digest(&self, pins: &Deployment, id: &[u8; 32], fee: Amount) -> Result<[u8; 32]> {
        let domain = pins.domain()?;
        let Self::To(to) = self else {
            return Ok(domain.payout(id, &pins.relayer, fee.0));
        };
        let separator = zecswap_core::TokenDomain {
            name: "ZecSwap".into(),
            version: "1".into(),
            chain_id: domain.chain_id,
            token: domain.contract,
        }
        .separator();
        let hash = keccak(&[
            &keccak(&[b"PayoutTo(bytes32 id,address to,address relayer,uint128 fee)"]),
            id,
            &address_word(&to.0),
            &address_word(&pins.relayer),
            &uint_word(fee.0),
        ]);
        Ok(keccak(&[b"\x19\x01", &separator, &hash]))
    }
}
