# Stock Trend Prediction Feature Design

## Overview

Add AI-powered trend prediction to the menu bar stock widget. Each stock displays an "uptrend probability" (0-100%) calculated by a DQN model trained on technical indicators.

## Architecture

```
┌─────────────────────────────────────────────────────────┐
│                    User's Mac                            │
│  ┌─────────────────────────────────────────────────┐   │
│  │         tradeManagerWidget (Swift)              │   │
│  │  ┌─────────────┐    ┌──────────────────────┐   │   │
│  │  │ Finnhub API │    │   Prediction Client  │   │   │
│  │  │ (prices)    │    │   (REST calls)       │   │   │
│  │  └─────────────┘    └──────────────────────┘   │   │
│  └─────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────┘
                          │
                          │ REST API (HTTPS)
                          ▼
┌─────────────────────────────────────────────────────────┐
│                 5090 GPU Server (Python)                 │
│  ┌──────────────────────────────────────────────────┐  │
│  │                 FastAPI Server                    │  │
│  │   GET /predict?ticker=AAPL                       │  │
│  └──────────────────────────────────────────────────┘  │
│  ┌──────────────┐  ┌─────────────┐  ┌──────────────┐  │
│  │ DQN Model    │  │ Indicators  │  │ yfinance     │  │
│  │ (PyTorch)    │  │ Calculator  │  │ Data Fetch   │  │
│  └──────────────┘  └─────────────┘  └──────────────┘  │
│  ┌──────────────────────────────────────────────────┐  │
│  │         Daily Trainer (cron job)                  │  │
│  └──────────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────────┘
```

## Decisions

| Item | Decision |
|------|----------|
| Display | Next to each stock: probability + arrow |
| Goal | Trend probability score (0-100%) |
| Data Source | Yahoo Finance (yfinance) |
| Training Server | 5090 GPU server (Python) |
| Algorithm | DQN (PyTorch) |
| Communication | REST API |
| Retraining | Daily automatic (after market close) |

## DQN Model Design

### State (8 features)
```python
state = [
    daily_change_pct,    # (current - prev_close) / prev_close * 100
    price_vs_ma5,        # current / MA5 - 1
    price_vs_ma20,       # current / MA20 - 1
    ma5_vs_ma20,         # MA5 / MA20 - 1 (golden cross detection)
    rsi_normalized,      # (RSI - 50) / 50 → -1 to +1
    analyst_score,       # (buy - sell) / total → -1 to +1
    volatility,          # 20-day std / mean price
    volume_ratio,        # today volume / 20-day avg volume
]
```

### Action
- 0: Predict decline
- 1: Predict rise
- Probability calculated via softmax(Q[1] - Q[0])

### Reward
```python
actual_change = (next_close - today_close) / today_close
if correct_prediction:
    reward = abs(actual_change) * 100
else:
    reward = -abs(actual_change) * 100
```

### Network
```
Input(8) → Dense(64, ReLU) → Dense(32, ReLU) → Dense(2)
```

## API Endpoints

### GET /predict
```json
{
  "ticker": "AAPL",
  "probability": 78,
  "signal": "bullish",
  "indicators": {
    "daily_change": 2.3,
    "rsi": 62,
    "ma_signal": "golden_cross",
    "analyst": "buy"
  },
  "model_version": "2026-02-04"
}
```

### GET /health
```json
{"status": "ok", "model_loaded": true}
```

## File Structure

### Swift App (modifications)
- `Services/PredictionAPI.swift` - New: REST client
- `Models/PredictionResult.swift` - New: Response model
- `Views/MenuBarContentView.swift` - Modified: Show predictions

### Python Server (new project)
```
stock-prediction-server/
├── app/
│   ├── main.py           # FastAPI server
│   ├── model.py          # DQN model
│   ├── indicators.py     # Technical indicators
│   ├── trainer.py        # Training logic
│   └── data_fetcher.py   # yfinance wrapper
├── models/               # Saved models
├── scripts/
│   └── daily_train.py    # Cron job script
├── requirements.txt
└── docker-compose.yml
```

## Implementation Order

1. Python server with DQN model
2. API endpoints
3. Daily training cron job
4. Swift PredictionAPI client
5. UI updates to show predictions
