# Real L2 Transaction Data Backup

This directory contains the complete collection of **609,839 real L2 transactions** collected for the 80% compression project.

## Files

1. **MASTER_609k_real_l2_transactions.json** (490.9 MB)
   - Complete consolidated dataset with all 609,839 transactions
   - Contains metadata and transaction array
   - Primary file for testing compression algorithms

2. **500k_real_transactions.json** (255 MB)
   - Original collection of 500,000 real L2 transactions
   - Source: Multiple L2 networks (Arbitrum, Optimism, Base, Polygon zkEVM)

3. **500k_real_l2_transactions.json** (236 MB)
   - Additional 109,839 real L2 transactions
   - Primarily from Base network

## Data Structure

Each transaction contains:
- `hash`: Real blockchain transaction hash
- `from`: Sender address
- `to`: Recipient address
- `input`: Transaction calldata (hex)
- `value`: Transaction value
- `gas`: Gas limit
- `gasPrice`: Gas price
- `blockNumber`: Block number
- `network`: L2 network name

## Usage

For compression testing, use the MASTER file:
```python
import json
with open('MASTER_609k_real_l2_transactions.json', 'r') as f:
    data = json.load(f)
    transactions = data['transactions']
    print(f"Loaded {len(transactions):,} transactions")
```

## Important

- This is REAL blockchain data (not synthetic)
- Do NOT delete or modify these files
- These files are the source data for achieving 80% compression
- Created: 2025-06-19

## Verification

Total transaction count: **609,839** real L2 transactions
