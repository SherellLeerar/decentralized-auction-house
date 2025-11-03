# Decentralized Auction House

A trustless auction platform for digital and physical goods built on blockchain technology.

## Overview

This project provides a decentralized auction system supporting English and Dutch auctions, bid escrow, anti-sniping mechanisms, and automated settlements for transparent and fair bidding.

## Features

- **English Auctions**: Traditional ascending bid auctions
- **Dutch Auctions**: Descending price auctions
- **Bid Escrow**: Secure bid fund management
- **Anti-Sniping**: Time extension on last-minute bids
- **Automated Settlements**: Trustless payment distribution

## Smart Contracts

### auction-manager

The core contract managing auction operations:

- Creates and manages auction listings
- Implements various auction mechanisms
- Tracks bids and bid history
- Handles auction duration and extensions

## Technical Architecture

Built on Stacks blockchain using Clarity smart contracts to provide:
- Transparent bidding process
- Escrow protection
- Automated settlements
- Immutable auction records
- Fair price discovery

## Use Cases

- **NFT Marketplaces**: Auction digital collectibles
- **Art Sales**: Transparent art auctions
- **Asset Liquidation**: Fair price discovery for assets
- **Charity Fundraising**: Transparent charity auctions
- **Domain Sales**: Auction premium domains

## Getting Started

### Prerequisites

- Clarinet installed
- Stacks wallet
- Basic understanding of Clarity smart contracts

### Installation

```bash
clarinet integrate
```

### Testing

```bash
clarinet test
```

## Contract Functions

The auction-manager contract provides:

- `create-auction`: Launch new auctions
- `place-bid`: Submit bids with escrow
- `finalize-auction`: Complete and settle auctions
- `cancel-auction`: Cancel auctions (if no bids)
- `withdraw-bid`: Reclaim outbid funds
- `get-auction-info`: Query auction details

## Contributing

Contributions are welcome! Please ensure all tests pass before submitting pull requests.

## License

MIT License

## Contact

For questions and support, please open an issue in the repository.
