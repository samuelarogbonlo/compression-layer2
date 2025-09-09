// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

/**
 * @title AddressDecoder
 * @author ZeroCompress Team
 * @notice Gas-optimized address decompression library
 * @dev Handles dictionary-based address compression and partial matching
 */
library AddressDecoder {
    
    // Address compression markers (must match Python implementation)
    uint8 private constant ADDR_FULL_DICT = 0xA0;
    uint8 private constant ADDR_PARTIAL_MATCH = 0xA1;
    uint8 private constant ADDR_CLUSTER = 0xA2;
    uint8 private constant ADDR_HUFFMAN = 0xA3;
    
    error InvalidAddressData();
    error AddressNotFound();
    error InvalidDictionary();
    
    /**
     * @notice Decode address-compressed data
     * @param data The compressed data containing addresses
     * @param addressDict Mapping from indices to addresses
     * @return decompressed The data with addresses decompressed
     */
    function decodeAddresses(
        bytes memory data, 
        mapping(uint16 => address) storage addressDict
    ) internal view returns (bytes memory decompressed) {
        
        if (data.length == 0) {
            return "";
        }
        
        // Estimate output size (addresses expand from 2-3 bytes to 20 bytes)
        uint256 estimatedSize = data.length * 3; // Conservative estimate
        decompressed = new bytes(estimatedSize);
        
        uint256 inputPos = 0;
        uint256 outputPos = 0;
        
        while (inputPos < data.length) {
            uint8 marker = uint8(data[inputPos]);
            
            if (marker == ADDR_FULL_DICT) {
                // Full dictionary lookup: [A0][index] or [A0][FF][index_high][index_low]
                (address addr, uint256 bytesConsumed) = _decodeDictionaryAddress(data, inputPos + 1, addressDict);
                _writeAddress(decompressed, outputPos, addr);
                outputPos += 20;
                inputPos += 1 + bytesConsumed;
                
            } else if (marker == ADDR_PARTIAL_MATCH) {
                // Partial match: [A1][base_index][diff_count][pos1][val1][pos2][val2]...
                (address addr, uint256 bytesConsumed) = _decodePartialMatch(data, inputPos + 1, addressDict);
                _writeAddress(decompressed, outputPos, addr);
                outputPos += 20;
                inputPos += 1 + bytesConsumed;
                
            } else if (marker == ADDR_CLUSTER) {
                // Cluster match: [A2][repr_index][diff_data...]
                (address addr, uint256 bytesConsumed) = _decodeClusterMatch(data, inputPos + 1, addressDict);
                _writeAddress(decompressed, outputPos, addr);
                outputPos += 20;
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
     * @notice Decode dictionary-based address
     * @param data Input data
     * @param offset Starting position
     * @param addressDict Address dictionary
     * @return addr Decoded address
     * @return bytesConsumed Number of bytes consumed
     */
    function _decodeDictionaryAddress(
        bytes memory data,
        uint256 offset,
        mapping(uint16 => address) storage addressDict
    ) private view returns (address addr, uint256 bytesConsumed) {
        
        if (offset >= data.length) revert InvalidAddressData();
        
        uint8 firstByte = uint8(data[offset]);
        uint16 index;
        
        if (firstByte == 0xFF) {
            // 16-bit index: [FF][index_high][index_low]
            if (offset + 2 >= data.length) revert InvalidAddressData();
            
            index = (uint16(uint8(data[offset + 1])) << 8) | uint16(uint8(data[offset + 2]));
            bytesConsumed = 3;
        } else {
            // 8-bit index
            index = uint16(firstByte);
            bytesConsumed = 1;
        }
        
        addr = addressDict[index];
        if (addr == address(0)) revert AddressNotFound();
    }
    
    /**
     * @notice Decode partial match address
     * @param data Input data
     * @param offset Starting position
     * @param addressDict Address dictionary
     * @return addr Decoded address
     * @return bytesConsumed Number of bytes consumed
     */
    function _decodePartialMatch(
        bytes memory data,
        uint256 offset,
        mapping(uint16 => address) storage addressDict
    ) private view returns (address addr, uint256 bytesConsumed) {
        
        if (offset + 2 >= data.length) revert InvalidAddressData();
        
        // Get base address from dictionary
        uint8 baseIndex = uint8(data[offset]);
        address baseAddr = addressDict[baseIndex];
        if (baseAddr == address(0)) revert AddressNotFound();
        
        uint8 diffCount = uint8(data[offset + 1]);
        bytesConsumed = 2;
        
        // Convert base address to bytes for modification
        bytes20 addrBytes = bytes20(baseAddr);
        
        // Apply differences
        for (uint8 i = 0; i < diffCount; i++) {
            if (offset + bytesConsumed + 1 >= data.length) revert InvalidAddressData();
            
            uint8 position = uint8(data[offset + bytesConsumed]);
            uint8 value = uint8(data[offset + bytesConsumed + 1]);
            
            if (position >= 20) revert InvalidAddressData();
            
            // Modify the address byte
            assembly {
                let bytePos := add(addrBytes, position)
                mstore8(bytePos, value)
            }
            
            bytesConsumed += 2;
        }
        
        addr = address(addrBytes);
    }
    
    /**
     * @notice Decode cluster match address
     * @param data Input data
     * @param offset Starting position
     * @param addressDict Address dictionary
     * @return addr Decoded address
     * @return bytesConsumed Number of bytes consumed
     */
    function _decodeClusterMatch(
        bytes memory data,
        uint256 offset,
        mapping(uint16 => address) storage addressDict
    ) private view returns (address addr, uint256 bytesConsumed) {
        
        if (offset >= data.length) revert InvalidAddressData();
        
        // Get representative address from dictionary
        uint8 reprIndex = uint8(data[offset]);
        address reprAddr = addressDict[reprIndex];
        if (reprAddr == address(0)) revert AddressNotFound();
        
        bytesConsumed = 1;
        
        // For simplicity in initial version, return representative address
        // In full implementation, would apply cluster-specific differences
        addr = reprAddr;
        
        // Skip difference data (simplified)
        if (offset + 1 < data.length) {
            uint8 diffLength = uint8(data[offset + 1]);
            bytesConsumed += 1 + diffLength;
        }
    }
    
    /**
     * @notice Write address to output buffer using assembly for gas efficiency
     */
    function _writeAddress(bytes memory output, uint256 startPos, address addr) private pure {
        require(startPos + 20 <= output.length, "Buffer overflow");
        
        bytes20 addrBytes = bytes20(addr);
        
        assembly {
            let outputPtr := add(add(output, 0x20), startPos)
            mstore(outputPtr, addrBytes)
        }
    }
    
    /**
     * @notice Scan data for potential address compression markers
     * @param data Input data to scan
     * @return hasAddresses True if address compression markers found
     */
    function scanForAddresses(bytes memory data) internal pure returns (bool hasAddresses) {
        for (uint256 i = 0; i < data.length; i++) {
            uint8 b = uint8(data[i]);
            if (b == ADDR_FULL_DICT || b == ADDR_PARTIAL_MATCH || b == ADDR_CLUSTER) {
                return true;
            }
        }
        return false;
    }
    
    /**
     * @notice Estimate decompressed size for address data
     * @param data Compressed data
     * @return estimatedSize Estimated size after decompression
     */
    function estimateDecompressedSize(bytes memory data) internal pure returns (uint256 estimatedSize) {
        uint256 pos = 0;
        estimatedSize = 0;
        
        while (pos < data.length) {
            uint8 marker = uint8(data[pos]);
            
            if (marker == ADDR_FULL_DICT) {
                estimatedSize += 20; // Address size
                pos += 2; // Assume 8-bit index for estimation
            } else if (marker == ADDR_PARTIAL_MATCH) {
                estimatedSize += 20; // Address size
                pos += 4; // Conservative estimate
            } else if (marker == ADDR_CLUSTER) {
                estimatedSize += 20; // Address size
                pos += 3; // Conservative estimate
            } else {
                estimatedSize += 1;
                pos += 1;
            }
        }
        
        return estimatedSize;
    }
    
    /**
     * @notice Verify address data integrity
     * @param data Address compressed data
     * @param addressDict Address dictionary for validation
     * @return isValid True if data format is valid
     */
    function verifyAddressData(
        bytes memory data,
        mapping(uint16 => address) storage addressDict
    ) internal view returns (bool isValid) {
        uint256 pos = 0;
        
        while (pos < data.length) {
            uint8 marker = uint8(data[pos]);
            
            if (marker == ADDR_FULL_DICT) {
                if (pos + 1 >= data.length) return false;
                
                uint8 indexByte = uint8(data[pos + 1]);
                if (indexByte == 0xFF) {
                    if (pos + 3 >= data.length) return false;
                    pos += 4;
                } else {
                    if (addressDict[indexByte] == address(0)) return false;
                    pos += 2;
                }
            } else if (marker == ADDR_PARTIAL_MATCH) {
                if (pos + 2 >= data.length) return false;
                
                uint8 baseIndex = uint8(data[pos + 1]);
                if (addressDict[baseIndex] == address(0)) return false;
                
                uint8 diffCount = uint8(data[pos + 2]);
                if (pos + 3 + (diffCount * 2) > data.length) return false;
                
                pos += 3 + (diffCount * 2);
            } else if (marker == ADDR_CLUSTER) {
                if (pos + 1 >= data.length) return false;
                pos += 2; // Simplified validation
            } else {
                pos += 1;
            }
        }
        
        return true;
    }
}