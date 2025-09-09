# ZeroCompress Web Interface

## Quick Start - Phase 1 Tryout Testing

### Option 1: Docker (Recommended)

```bash
# Pull and run the testing image
docker pull zerocompress/l2-testing:latest
docker run -p 8080:8080 zerocompress/l2-testing:latest
```

### Option 2: Build from Source

```bash
# Clone and build
git clone <repo-url>
cd zero-compress
cargo build --release

# Start web server
./target/release/zero_compress serve
```

### Option 3: Docker Compose

```bash
docker-compose up -d
```

## Usage

1. **Upload Interface**: http://localhost:8080/
   - Drag and drop your transaction JSON file
   - See instant compression results

2. **Dashboard**: http://localhost:8080/dashboard
   - View performance metrics
   - Track compression statistics across networks

## File Format

Upload JSON files with transaction data:

```json
[
  {
    "hash": "0x123...",
    "from": "0xabc...",
    "to": "0xdef...",
    "input": "0x456...",
    "value": "1000000000000000000",
    "gas": 21000,
    "gasPrice": 20000000000,
    "blockNumber": 12345,
    "network": "arbitrum"
  }
]
```

## API Endpoints

- `GET /` - Upload interface
- `POST /upload` - Process transaction file
- `GET /dashboard` - Analytics dashboard
- `GET /api/stats` - JSON statistics

## Expected Results

- **Compression Ratio**: 70-75% typical
- **Processing Speed**: <5ms per transaction
- **Monthly Savings**: Estimated L1 gas cost reduction

## Testing Your Data

```bash
# Test with your transaction file
curl -X POST http://localhost:8080/upload \
  -F "file=@your_transactions.json"
```

## Next Steps

After successful testing:
1. Review compression results
2. Contact us for Phase 2 production deployment
3. Integrate with your sequencer infrastructure

## Support

- Technical questions: [contact]
- Integration support: [contact]
- Performance optimization: [contact]