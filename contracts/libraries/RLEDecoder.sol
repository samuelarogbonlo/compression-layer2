// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

/**
 * @title RLEDecoder
 * @author ZeroCompress Team
 * @notice Gas-optimized Run-Length Encoding decoder for zero-byte sequences
 * @dev Uses assembly for maximum gas efficiency
 */
library RLEDecoder {
    
    // RLE markers (must match Python implementation)
    uint8 private constant RLE_MARKER_SHORT = 0xF0;   // 3-255 zeros (2 bytes total)
    uint8 private constant RLE_MARKER_MEDIUM = 0xF1;  // 256-65535 zeros (3 bytes total)
    uint8 private constant RLE_MARKER_LONG = 0xF2;    // >65535 zeros (5 bytes total)
    
    // Adaptive RLE marker
    uint8 private constant ADAPTIVE_RLE_MARKER = 0xF0;
    
    error InvalidRLEData();
    error RLESequenceTooLong();
    
    /**
     * @notice Decode RLE compressed data
     * @param data The RLE compressed data
     * @return decompressed The decompressed data
     */
    function decodeRLE(bytes memory data) internal pure returns (bytes memory decompressed) {
        if (data.length == 0) {
            return "";
        }
        
        // Estimate output size to minimize memory allocations
        uint256 estimatedSize = _estimateDecompressedSize(data);
        decompressed = new bytes(estimatedSize);
        
        uint256 inputPos = 0;
        uint256 outputPos = 0;
        
        while (inputPos < data.length) {
            uint8 currentByte = uint8(data[inputPos]);
            
            if (currentByte == RLE_MARKER_SHORT) {
                // Short RLE: [F0][length]
                if (inputPos + 1 >= data.length) revert InvalidRLEData();
                
                uint256 zeroCount = uint8(data[inputPos + 1]);
                _writeZeros(decompressed, outputPos, zeroCount);
                outputPos += zeroCount;
                inputPos += 2;
                
            } else if (currentByte == RLE_MARKER_MEDIUM) {
                // Medium RLE: [F1][length_high][length_low]
                if (inputPos + 2 >= data.length) revert InvalidRLEData();
                
                uint256 zeroCount = (uint256(uint8(data[inputPos + 1])) << 8) | 
                                   uint256(uint8(data[inputPos + 2]));
                _writeZeros(decompressed, outputPos, zeroCount);
                outputPos += zeroCount;
                inputPos += 3;
                
            } else if (currentByte == RLE_MARKER_LONG) {
                // Long RLE: [F2][length_3][length_2][length_1][length_0]
                if (inputPos + 4 >= data.length) revert InvalidRLEData();
                
                uint256 zeroCount = (uint256(uint8(data[inputPos + 1])) << 24) |
                                   (uint256(uint8(data[inputPos + 2])) << 16) |
                                   (uint256(uint8(data[inputPos + 3])) << 8) |
                                   uint256(uint8(data[inputPos + 4]));
                                   
                if (zeroCount > 1000000) revert RLESequenceTooLong(); // Sanity check
                
                _writeZeros(decompressed, outputPos, zeroCount);
                outputPos += zeroCount;
                inputPos += 5;
                
            } else if (currentByte == ADAPTIVE_RLE_MARKER) {
                // Adaptive RLE with variable-length encoding
                (uint256 zeroCount, uint256 bytesConsumed) = _decodeVariableLength(data, inputPos + 1);
                _writeZeros(decompressed, outputPos, zeroCount);
                outputPos += zeroCount;
                inputPos += 1 + bytesConsumed;
                
            } else {
                // Regular byte - copy as-is
                if (outputPos >= decompressed.length) {
                    // Expand array if needed
                    bytes memory expanded = new bytes(decompressed.length * 2);
                    for (uint256 i = 0; i < outputPos; i++) {
                        expanded[i] = decompressed[i];
                    }
                    decompressed = expanded;
                }
                
                decompressed[outputPos] = bytes1(currentByte);
                outputPos++;
                inputPos++;
            }
        }
        
        // Trim array to actual size
        if (outputPos < decompressed.length) {
            assembly {
                mstore(decompressed, outputPos)
            }
        }
    }
    
    /**
     * @notice Write zeros to output buffer using assembly for gas efficiency
     */
    function _writeZeros(bytes memory output, uint256 startPos, uint256 count) private pure {
        if (count == 0) return;
        
        // Ensure we don't write beyond array bounds
        require(startPos + count <= output.length, "Buffer overflow");
        
        assembly {
            let outputPtr := add(add(output, 0x20), startPos)
            let endPtr := add(outputPtr, count)
            
            // Write zeros in 32-byte chunks for efficiency
            for {} lt(outputPtr, endPtr) {} {
                let remaining := sub(endPtr, outputPtr)
                
                switch iszero(lt(remaining, 32))
                case 1 {
                    // Write 32 zeros
                    mstore(outputPtr, 0)
                    outputPtr := add(outputPtr, 32)
                }
                default {
                    // Write remaining zeros one by one
                    mstore8(outputPtr, 0)
                    outputPtr := add(outputPtr, 1)
                }
            }
        }
    }
    
    /**
     * @notice Decode variable-length encoded sequence length
     * @param data Input data
     * @param offset Starting position
     * @return length Decoded length
     * @return bytesConsumed Number of bytes consumed
     */
    function _decodeVariableLength(bytes memory data, uint256 offset) 
        private 
        pure 
        returns (uint256 length, uint256 bytesConsumed) 
    {
        if (offset >= data.length) revert InvalidRLEData();
        
        uint8 firstByte = uint8(data[offset]);
        
        if (firstByte < 0x80) {
            // Single byte encoding
            length = firstByte;
            bytesConsumed = 1;
        } else if (firstByte < 0xC0) {
            // Two byte encoding
            if (offset + 1 >= data.length) revert InvalidRLEData();
            
            length = ((firstByte & 0x7F) << 8) | uint8(data[offset + 1]);
            bytesConsumed = 2;
        } else {
            // Four byte encoding
            if (offset + 3 >= data.length) revert InvalidRLEData();
            
            length = (uint256(uint8(data[offset + 1])) << 16) |
                    (uint256(uint8(data[offset + 2])) << 8) |
                    uint256(uint8(data[offset + 3]));
            bytesConsumed = 4;
        }
    }
    
    /**
     * @notice Estimate decompressed size to minimize memory allocations
     */
    function _estimateDecompressedSize(bytes memory data) private pure returns (uint256 estimate) {
        uint256 pos = 0;
        estimate = 0;
        
        while (pos < data.length) {
            uint8 currentByte = uint8(data[pos]);
            
            if (currentByte == RLE_MARKER_SHORT && pos + 1 < data.length) {
                estimate += uint8(data[pos + 1]);
                pos += 2;
            } else if (currentByte == RLE_MARKER_MEDIUM && pos + 2 < data.length) {
                estimate += (uint256(uint8(data[pos + 1])) << 8) | uint256(uint8(data[pos + 2]));
                pos += 3;
            } else if (currentByte == RLE_MARKER_LONG && pos + 4 < data.length) {
                uint256 zeroCount = (uint256(uint8(data[pos + 1])) << 24) |
                                   (uint256(uint8(data[pos + 2])) << 16) |
                                   (uint256(uint8(data[pos + 3])) << 8) |
                                   uint256(uint8(data[pos + 4]));
                estimate += zeroCount;
                pos += 5;
            } else if (currentByte == ADAPTIVE_RLE_MARKER && pos + 1 < data.length) {
                // Quick estimate for adaptive RLE
                estimate += uint8(data[pos + 1]); // Simplified
                pos += 2;
            } else {
                estimate += 1;
                pos += 1;
            }
        }
        
        // Add 20% buffer to avoid frequent reallocations
        estimate = (estimate * 120) / 100;
        
        // Minimum allocation
        if (estimate < 1024) {
            estimate = 1024;
        }
    }
    
    /**
     * @notice Verify RLE data integrity without full decompression
     * @param data The RLE data to verify
     * @return isValid True if data is valid RLE format
     */
    function verifyRLE(bytes memory data) internal pure returns (bool isValid) {
        uint256 pos = 0;
        
        while (pos < data.length) {
            uint8 currentByte = uint8(data[pos]);
            
            if (currentByte == RLE_MARKER_SHORT) {
                if (pos + 1 >= data.length) return false;
                pos += 2;
            } else if (currentByte == RLE_MARKER_MEDIUM) {
                if (pos + 2 >= data.length) return false;
                pos += 3;
            } else if (currentByte == RLE_MARKER_LONG) {
                if (pos + 4 >= data.length) return false;
                
                // Check for reasonable sequence length
                uint256 zeroCount = (uint256(uint8(data[pos + 1])) << 24) |
                                   (uint256(uint8(data[pos + 2])) << 16) |
                                   (uint256(uint8(data[pos + 3])) << 8) |
                                   uint256(uint8(data[pos + 4]));
                                   
                if (zeroCount > 10000000) return false; // Sanity check
                pos += 5;
            } else if (currentByte == ADAPTIVE_RLE_MARKER) {
                if (pos + 1 >= data.length) return false;
                
                // Simple validation for adaptive RLE
                if (pos + 2 >= data.length) return false;
                pos += 2; // Simplified - skip variable length validation
            } else {
                pos += 1;
            }
        }
        
        return true;
    }
}