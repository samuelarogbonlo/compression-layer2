// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

/**
 * @title FunctionSelectorDecoder
 * @author ZeroCompress Team
 * @notice Gas-optimized function selector decompression library
 * @dev Handles dictionary-based function selector compression
 */
library FunctionSelectorDecoder {
    
    // Function selector compression markers (must match Python implementation)
    uint8 private constant FUNC_COMPRESSED = 0xF1;
    uint8 private constant FUNC_UNCOMPRESSED = 0xFF;
    uint8 private constant FUNC_DICT_LOOKUP = 0xF5;
    uint8 private constant FUNC_PATTERN = 0xF6;
    
    error InvalidFunctionData();
    error FunctionSelectorNotFound();
    error InvalidDictionary();
    
    /**
     * @notice Decode function selector compressed data
     * @param data The compressed data containing function selectors
     * @param functionDict Mapping from indices to function selectors
     * @return decompressed The data with function selectors decompressed
     */
    function decodeFunctionSelectors(
        bytes memory data, 
        mapping(uint8 => bytes4) storage functionDict
    ) internal view returns (bytes memory decompressed) {
        
        if (data.length == 0) {
            return "";
        }
        
        // Estimate output size (function selectors expand from 1-2 bytes to 4 bytes)
        uint256 estimatedSize = data.length + (data.length / 2); // Conservative estimate
        decompressed = new bytes(estimatedSize);
        
        uint256 inputPos = 0;
        uint256 outputPos = 0;
        
        while (inputPos < data.length) {
            uint8 marker = uint8(data[inputPos]);
            
            if (marker == FUNC_COMPRESSED) {
                // Compressed function selector: [F1][index]
                if (inputPos + 1 >= data.length) revert InvalidFunctionData();
                
                uint8 index = uint8(data[inputPos + 1]);
                bytes4 selector = functionDict[index];
                if (selector == bytes4(0)) revert FunctionSelectorNotFound();
                
                _writeSelector(decompressed, outputPos, selector);
                outputPos += 4;
                inputPos += 2;
                
            } else if (marker == FUNC_DICT_LOOKUP) {
                // Dictionary lookup with extended index: [F5][index]
                if (inputPos + 1 >= data.length) revert InvalidFunctionData();
                
                uint8 index = uint8(data[inputPos + 1]);
                bytes4 selector = functionDict[index];
                if (selector == bytes4(0)) revert FunctionSelectorNotFound();
                
                _writeSelector(decompressed, outputPos, selector);
                outputPos += 4;
                inputPos += 2;
                
            } else if (marker == FUNC_PATTERN) {
                // Pattern-based function selector: [F6][pattern_id][diff_bytes...]
                (bytes4 selector, uint256 bytesConsumed) = _decodePatternSelector(data, inputPos + 1, functionDict);
                _writeSelector(decompressed, outputPos, selector);
                outputPos += 4;
                inputPos += 1 + bytesConsumed;
                
            } else if (marker == FUNC_UNCOMPRESSED) {
                // Uncompressed function selector: [FF][4 bytes]
                if (inputPos + 4 >= data.length) revert InvalidFunctionData();
                
                bytes4 selector = bytes4(
                    (bytes32(uint256(uint8(data[inputPos + 1]))) << 24) |
                    (bytes32(uint256(uint8(data[inputPos + 2]))) << 16) |
                    (bytes32(uint256(uint8(data[inputPos + 3]))) << 8) |
                    bytes32(uint256(uint8(data[inputPos + 4])))
                );
                
                _writeSelector(decompressed, outputPos, selector);
                outputPos += 4;
                inputPos += 5;
                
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
                
                decompressed[outputPos] = bytes1(marker);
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
     * @notice Decode pattern-based function selector
     * @param data Input data
     * @param offset Starting position
     * @param functionDict Function selector dictionary
     * @return selector Decoded function selector
     * @return bytesConsumed Number of bytes consumed
     */
    function _decodePatternSelector(
        bytes memory data,
        uint256 offset,
        mapping(uint8 => bytes4) storage functionDict
    ) private view returns (bytes4 selector, uint256 bytesConsumed) {
        
        if (offset >= data.length) revert InvalidFunctionData();
        
        uint8 patternId = uint8(data[offset]);
        bytes4 baseSelector = functionDict[patternId];
        if (baseSelector == bytes4(0)) revert FunctionSelectorNotFound();
        
        bytesConsumed = 1;
        
        // For simplicity in initial version, return base selector
        // In full implementation, would apply pattern-specific modifications
        selector = baseSelector;
        
        // Skip pattern difference data (simplified)
        if (offset + 1 < data.length) {
            uint8 diffLength = uint8(data[offset + 1]);
            if (diffLength > 0 && diffLength <= 4) {
                bytesConsumed += 1 + diffLength;
                
                // Apply differences to base selector (simplified implementation)
                bytes4 modified = baseSelector;
                for (uint8 i = 0; i < diffLength && offset + 2 + i < data.length; i++) {
                    uint8 diffByte = uint8(data[offset + 2 + i]);
                    // Apply XOR modification (example pattern)
                    modified = bytes4(uint32(modified) ^ (uint32(diffByte) << (8 * (3 - i))));
                }
                selector = modified;
            }
        }
    }
    
    /**
     * @notice Write function selector to output buffer using assembly for gas efficiency
     */
    function _writeSelector(bytes memory output, uint256 startPos, bytes4 selector) private pure {
        require(startPos + 4 <= output.length, "Buffer overflow");
        
        assembly {
            let outputPtr := add(add(output, 0x20), startPos)
            mstore(outputPtr, selector)
        }
    }
    
    /**
     * @notice Scan data for potential function selector compression markers
     * @param data Input data to scan
     * @return hasFunctionSelectors True if function selector compression markers found
     */
    function scanForFunctionSelectors(bytes memory data) internal pure returns (bool hasFunctionSelectors) {
        for (uint256 i = 0; i < data.length; i++) {
            uint8 b = uint8(data[i]);
            if (b == FUNC_COMPRESSED || b == FUNC_DICT_LOOKUP || b == FUNC_PATTERN) {
                return true;
            }
        }
        return false;
    }
    
    /**
     * @notice Estimate decompressed size for function selector data
     * @param data Compressed data
     * @return estimatedSize Estimated size after decompression
     */
    function estimateDecompressedSize(bytes memory data) internal pure returns (uint256 estimatedSize) {
        uint256 pos = 0;
        estimatedSize = 0;
        
        while (pos < data.length) {
            uint8 marker = uint8(data[pos]);
            
            if (marker == FUNC_COMPRESSED || marker == FUNC_DICT_LOOKUP) {
                estimatedSize += 4; // Function selector size
                pos += 2; // Marker + index
            } else if (marker == FUNC_PATTERN) {
                estimatedSize += 4; // Function selector size
                pos += 3; // Conservative estimate
            } else if (marker == FUNC_UNCOMPRESSED) {
                estimatedSize += 4; // Function selector size
                pos += 5; // Marker + 4 bytes
            } else {
                estimatedSize += 1;
                pos += 1;
            }
        }
        
        return estimatedSize;
    }
    
    /**
     * @notice Verify function selector data integrity
     * @param data Function selector compressed data
     * @param functionDict Function selector dictionary for validation
     * @return isValid True if data format is valid
     */
    function verifyFunctionSelectorData(
        bytes memory data,
        mapping(uint8 => bytes4) storage functionDict
    ) internal view returns (bool isValid) {
        uint256 pos = 0;
        
        while (pos < data.length) {
            uint8 marker = uint8(data[pos]);
            
            if (marker == FUNC_COMPRESSED || marker == FUNC_DICT_LOOKUP) {
                if (pos + 1 >= data.length) return false;
                
                uint8 index = uint8(data[pos + 1]);
                if (functionDict[index] == bytes4(0)) return false;
                pos += 2;
            } else if (marker == FUNC_PATTERN) {
                if (pos + 1 >= data.length) return false;
                
                uint8 patternId = uint8(data[pos + 1]);
                if (functionDict[patternId] == bytes4(0)) return false;
                
                pos += 2; // Simplified validation
                
                // Skip pattern data
                if (pos < data.length) {
                    uint8 diffLength = uint8(data[pos]);
                    if (pos + diffLength >= data.length) return false;
                    pos += 1 + diffLength;
                }
            } else if (marker == FUNC_UNCOMPRESSED) {
                if (pos + 4 >= data.length) return false;
                pos += 5;
            } else {
                pos += 1;
            }
        }
        
        return true;
    }
    
    /**
     * @notice Get common function selector patterns for optimization
     * @return patterns Array of common function selector patterns
     */
    function getCommonPatterns() internal pure returns (bytes4[] memory patterns) {
        patterns = new bytes4[](10);
        
        // Common DeFi function selectors
        patterns[0] = 0xa9059cbb; // transfer(address,uint256)
        patterns[1] = 0x23b872dd; // transferFrom(address,address,uint256)
        patterns[2] = 0x095ea7b3; // approve(address,uint256)
        patterns[3] = 0x70a08231; // balanceOf(address)
        patterns[4] = 0x18160ddd; // totalSupply()
        patterns[5] = 0xdd62ed3e; // allowance(address,address)
        patterns[6] = 0x40c10f19; // mint(address,uint256)
        patterns[7] = 0x42966c68; // burn(uint256)
        patterns[8] = 0x8da5cb5b; // owner()
        patterns[9] = 0xf2fde38b; // transferOwnership(address)
    }
    
    /**
     * @notice Build optimized function selector dictionary
     * @param commonSelectors Array of commonly used function selectors
     * @return indices Array of dictionary indices
     * @return selectors Array of function selectors
     */
    function buildOptimizedDictionary(bytes4[] memory commonSelectors) 
        internal 
        pure 
        returns (uint8[] memory indices, bytes4[] memory selectors) 
    {
        uint256 length = commonSelectors.length;
        if (length > 255) length = 255; // Limit to uint8 range
        
        indices = new uint8[](length);
        selectors = new bytes4[](length);
        
        for (uint256 i = 0; i < length; i++) {
            indices[i] = uint8(i);
            selectors[i] = commonSelectors[i];
        }
    }
}