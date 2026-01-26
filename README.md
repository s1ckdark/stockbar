# Stockbar

A lightweight macOS menu bar app that displays your stock portfolio value in real-time. Shows prices in USD, KRW, or both currencies.

![macOS](https://img.shields.io/badge/macOS-13.0+-blue)
![Swift](https://img.shields.io/badge/Swift-5.9+-orange)
![License](https://img.shields.io/badge/License-MIT-green)

## Features

- **Real-time stock prices** via Finnhub API (free tier: 60 requests/min)
- **Dual currency display** - USD, KRW, or both
- **Live exchange rate** - USD/KRW rate updated automatically
- **Portfolio tracking** - Track multiple holdings with cost basis
- **Drag & drop reordering** - Organize your holdings list
- **Auto-refresh** - Updates every 60 seconds

## Screenshots

```
┌──────────────────────────────────────┐
│ 📈 $10,000.00 / ₩13,500,000         │  Menu Bar
└──────────────────────────────────────┘

┌──────────────────────────────────────┐
│ Total          $10,000.00 / ₩13.5M  │
│ Cost            $8,000.00 / ₩10.8M  │
│ P/L    $2,000.00 (25%)   ₩2,700,000 │
│ Rate         1 USD = 1,350.00 KRW   │
├──────────────────────────────────────┤
│ AAPL                      $5,000.00 │
│ GOOGL                     $3,000.00 │
│ MSFT                      $2,000.00 │
├──────────────────────────────────────┤
│ [Refresh Now]                       │
│ [Edit Holdings & API Settings]      │
│ [Quit]                              │
└──────────────────────────────────────┘
```

## Installation

### Download DMG (Recommended)

1. Download `Stockbar-x.x.x.dmg` from [Releases](../../releases)
2. Open DMG and drag app to Applications
3. Right-click app → Open (first time only, to bypass Gatekeeper)

### Build from Source

```bash
git clone https://github.com/YOUR_USERNAME/stockbar.git
cd stockbar
swift build -c release
open .build/release/tradeManagerWidget
```

## Setup

1. Get a free API key from [finnhub.io](https://finnhub.io)
2. Launch the app (appears in menu bar as 📈)
3. Click → **Edit Holdings & API Settings**
4. Enter your Finnhub API key
5. Add your holdings (ticker, shares, cost basis)

## Configuration

| Setting | Description |
|---------|-------------|
| **API Key** | Your Finnhub API key |
| **Currency** | USD, KRW, or Both |
| **Holdings** | Stock symbol, share count, average cost |

## Tech Stack

- **SwiftUI** - Native macOS UI
- **Finnhub API** - Real-time stock data
- **ExchangeRate-API** - USD/KRW exchange rate (no API key needed)

## Requirements

- macOS 13.0 (Ventura) or later
- Finnhub API key (free)

## License

MIT License - See [LICENSE](LICENSE) for details.

## Contributing

Pull requests welcome! Please open an issue first to discuss changes.
