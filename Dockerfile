# Build stage  
FROM rust:1.80-slim AS builder

# Install build dependencies
RUN apt-get update && apt-get install -y \
    pkg-config \
    libssl-dev \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# Copy manifests first for better caching
COPY Cargo.toml Cargo.lock ./

# Build dependencies only (better Docker layer caching)
RUN mkdir src && \
    echo "fn main() {}" > src/main.rs && \
    cargo build --release && \
    rm -rf src

# Copy source code
COPY src ./src

# Copy static files for build
COPY static ./static

# Build for release
RUN cargo build --release

# Runtime stage - use distroless for security
FROM gcr.io/distroless/cc-debian12:latest

WORKDIR /app

# Copy the binary from builder with proper ownership
COPY --from=builder --chown=nonroot:nonroot /app/target/release/zero_compress /app/zero_compress

# Copy static files with proper ownership
COPY --chown=nonroot:nonroot static ./static

# Switch to non-root user
USER nonroot:nonroot

# Add metadata
LABEL org.opencontainers.image.title="ZeroCompress L2 Testing"
LABEL org.opencontainers.image.description="L2 transaction compression testing interface"
LABEL org.opencontainers.image.vendor="ZeroCompress"
LABEL org.opencontainers.image.version="1.0.0"
LABEL org.opencontainers.image.licenses="MIT"

# Health check
HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --retries=3 \
    CMD ["/app/zero_compress", "--version"] || exit 1

# Set the startup command
ENTRYPOINT ["/app/zero_compress"]
CMD ["serve"]

# Expose port
EXPOSE 8080