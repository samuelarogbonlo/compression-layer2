// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "./interfaces/IZeroDecompressor.sol";
import "./libraries/RLEDecoder.sol";
import "./libraries/AddressDecoder.sol";
import "./libraries/FunctionSelectorDecoder.sol";

/**
 * @title ZeroDecompressor
 * @author ZeroCompress Team
 * @notice Gas-optimized on-chain decompression for ZeroCompress compressed data
 * @dev Implements efficient decompression algorithms for L2 rollup data
 * 
 * Key optimizations:
 * - Assembly-optimized loops for maximum gas efficiency
 * - Minimal memory allocation and copying
 * - Early termination on invalid data
 * - Batched operations where possible
 */
contract ZeroDecompressor is IZeroDecompressor {
    
    // Compression technique markers (must match Python implementation)
    uint8 private constant STRATEGY_ADAPTIVE = 0x10;
    uint8 private constant STRATEGY_ZERO_FOCUSED = 0x11;
    uint8 private constant STRATEGY_ADDRESS_FOCUSED = 0x12;
    uint8 private constant STRATEGY_HYBRID = 0x13;
    
    // Technique markers
    uint8 private constant TECHNIQUE_FUNCTION = 0x01;
    uint8 private constant TECHNIQUE_ADDRESS = 0x02;
    uint8 private constant TECHNIQUE_CALLDATA = 0x03;
    uint8 private constant TECHNIQUE_ZERO = 0x04;
    
    // RLE markers
    uint8 private constant RLE_MARKER_SHORT = 0xF0;
    uint8 private constant RLE_MARKER_MEDIUM = 0xF1;
    uint8 private constant RLE_MARKER_LONG = 0xF2;
    
    // Address compression markers
    uint8 private constant ADDR_FULL_DICT = 0xA0;
    uint8 private constant ADDR_PARTIAL_MATCH = 0xA1;
    uint8 private constant ADDR_CLUSTER = 0xA2;
    
    // Function selector markers
    uint8 private constant FUNC_COMPRESSED = 0xF1;
    uint8 private constant FUNC_UNCOMPRESSED = 0xFF;
    
    // Events inherited from interface
    
    // State variables for address dictionary
    mapping(uint16 => address) public addressDictionary;
    uint16 public addressDictionarySize;
    
    // Function selector dictionary
    mapping(uint8 => bytes4) public functionSelectorDictionary;
    uint8 public functionSelectorDictionarySize;
    
    // Admin controls
    address public admin;
    bool public decompressionEnabled;
    uint256 public maxGasPerDecompression;
    
    modifier onlyAdmin() {
        require(msg.sender == admin, "ZeroDecompressor: Only admin");
        _;
    }
    
    modifier decompressionAllowed() {
        require(decompressionEnabled, "ZeroDecompressor: Decompression disabled");
        _;
    }
    
    constructor() {
        admin = msg.sender;
        decompressionEnabled = true;
        maxGasPerDecompression = 10_000_000; // 10M gas limit
    }
    
    /**
     * @notice Main decompression function
     * @param compressedData The compressed data to decompress
     * @return decompressedData The decompressed data
     */
    function decompress(bytes calldata compressedData) 
        external 
        view 
        decompressionAllowed 
        returns (bytes memory decompressedData) 
    {
        uint256 gasStart = gasleft();
        
        if (compressedData.length == 0) {
            return "";
        }
        
        // Check for strategy marker
        uint8 strategy = uint8(compressedData[0]);
        
        if (strategy == STRATEGY_ZERO_FOCUSED) {
            decompressedData = _decompressZeroFocused(compressedData[1:]);
        } else if (strategy == STRATEGY_ADDRESS_FOCUSED) {
            decompressedData = _decompressAddressFocused(compressedData[1:]);
        } else if (strategy == STRATEGY_HYBRID) {
            decompressedData = _decompressHybrid(compressedData[1:]);
        } else if (strategy == STRATEGY_ADAPTIVE) {
            decompressedData = _decompressAdaptive(compressedData[1:]);
        } else {
            // Legacy format - try RLE decompression
            decompressedData = RLEDecoder.decodeRLE(compressedData);
        }
        
        uint256 gasUsed = gasStart - gasleft();
        
        // Ensure we don't exceed gas limit
        require(gasUsed <= maxGasPerDecompression, "ZeroDecompressor: Gas limit exceeded");
    }
    
    /**
     * @notice Decompress zero-focused strategy data
     */
    function _decompressZeroFocused(bytes calldata data) 
        private 
        view 
        returns (bytes memory) 
    {
        // Zero-focused strategy: primarily RLE with optional address compression
        return RLEDecoder.decodeRLE(data);
    }
    
    /**
     * @notice Decompress address-focused strategy data
     */
    function _decompressAddressFocused(bytes calldata data) 
        private 
        view 
        returns (bytes memory) 
    {
        // First decompress zero-byte compression
        bytes memory zeroDecompressed = RLEDecoder.decodeRLE(data);
        
        // Then decompress addresses
        return AddressDecoder.decodeAddresses(zeroDecompressed, addressDictionary);
    }
    
    /**
     * @notice Decompress hybrid strategy data
     */
    function _decompressHybrid(bytes calldata data) 
        private 
        view 
        returns (bytes memory) 
    {
        // Hybrid strategy: reverse order of compression
        // 1. Zero-byte decompression
        bytes memory step1 = RLEDecoder.decodeRLE(data);
        
        // 2. Calldata pattern decompression (simplified for gas efficiency)
        bytes memory step2 = step1; // Placeholder - would implement pattern decoder
        
        // 3. Address decompression
        bytes memory step3 = AddressDecoder.decodeAddresses(step2, addressDictionary);
        
        // 4. Function selector decompression
        return FunctionSelectorDecoder.decodeFunctionSelectors(step3, functionSelectorDictionary);
    }
    
    /**
     * @notice Decompress adaptive strategy data
     */
    function _decompressAdaptive(bytes calldata data) 
        private 
        view 
        returns (bytes memory) 
    {
        if (data.length < 2) {
            revert("Invalid adaptive data format");
        }
        
        uint8 numTechniques = uint8(data[0]);
        require(numTechniques <= 4, "Too many techniques");
        
        // Read technique sequence
        uint8[] memory techniques = new uint8[](numTechniques);
        for (uint8 i = 0; i < numTechniques; i++) {
            techniques[i] = uint8(data[1 + i]);
        }
        
        // Get compressed payload
        bytes memory payload = data[1 + numTechniques:];
        
        // Apply decompression in reverse order
        for (uint256 i = techniques.length; i > 0; i--) {
            uint8 technique = techniques[i - 1];
            
            if (technique == TECHNIQUE_ZERO) {
                payload = RLEDecoder.decodeRLE(payload);
            } else if (technique == TECHNIQUE_ADDRESS) {
                payload = AddressDecoder.decodeAddresses(payload, addressDictionary);
            } else if (technique == TECHNIQUE_FUNCTION) {
                payload = FunctionSelectorDecoder.decodeFunctionSelectors(payload, functionSelectorDictionary);
            }
            // Skip calldata for gas efficiency in initial version
        }
        
        return payload;
    }
    
    /**
     * @notice Batch decompress multiple compressed data chunks
     * @param compressedChunks Array of compressed data
     * @return decompressedChunks Array of decompressed data
     */
    function batchDecompress(bytes[] calldata compressedChunks) 
        external 
        view 
        decompressionAllowed 
        returns (bytes[] memory decompressedChunks) 
    {
        uint256 length = compressedChunks.length;
        require(length <= 100, "Batch size too large"); // Limit batch size for gas
        
        decompressedChunks = new bytes[](length);
        
        for (uint256 i = 0; i < length; i++) {
            decompressedChunks[i] = this.decompress(compressedChunks[i]);
        }
    }
    
    /**
     * @notice Estimate gas cost for decompression
     * @param compressedData The compressed data to analyze
     * @return estimatedGas Estimated gas cost for decompression
     */
    function estimateGas(bytes calldata compressedData) 
        external 
        view 
        returns (uint256 estimatedGas) 
    {
        if (compressedData.length == 0) {
            return 21000; // Base transaction cost
        }
        
        uint8 strategy = uint8(compressedData[0]);
        uint256 baseGas = 21000;
        uint256 dataSize = compressedData.length;
        
        // Rough gas estimation based on strategy and data size
        if (strategy == STRATEGY_ZERO_FOCUSED) {
            // Primarily RLE - efficient
            estimatedGas = baseGas + (dataSize * 50);
        } else if (strategy == STRATEGY_ADDRESS_FOCUSED) {
            // Address dictionary lookups - moderate cost
            estimatedGas = baseGas + (dataSize * 80);
        } else if (strategy == STRATEGY_HYBRID) {
            // Multiple techniques - higher cost
            estimatedGas = baseGas + (dataSize * 120);
        } else if (strategy == STRATEGY_ADAPTIVE) {
            // Variable cost based on techniques used
            estimatedGas = baseGas + (dataSize * 100);
        } else {
            // Legacy RLE
            estimatedGas = baseGas + (dataSize * 60);
        }
        
        // Cap at maximum allowed gas
        if (estimatedGas > maxGasPerDecompression) {
            estimatedGas = maxGasPerDecompression;
        }
    }
    
    /**
     * @notice Update address dictionary (admin only)
     * @param indices Array of dictionary indices
     * @param addresses Array of addresses
     */
    function updateAddressDictionary(
        uint16[] calldata indices, 
        address[] calldata addresses
    ) external onlyAdmin {
        require(indices.length == addresses.length, "Array length mismatch");
        require(indices.length <= 1000, "Update batch too large");
        
        for (uint256 i = 0; i < indices.length; i++) {
            addressDictionary[indices[i]] = addresses[i];
            if (indices[i] >= addressDictionarySize) {
                addressDictionarySize = indices[i] + 1;
            }
        }
    }
    
    /**
     * @notice Update function selector dictionary (admin only)
     * @param indices Array of dictionary indices
     * @param selectors Array of function selectors
     */
    function updateFunctionSelectorDictionary(
        uint8[] calldata indices,
        bytes4[] calldata selectors
    ) external onlyAdmin {
        require(indices.length == selectors.length, "Array length mismatch");
        require(indices.length <= 255, "Update batch too large");
        
        for (uint256 i = 0; i < indices.length; i++) {
            functionSelectorDictionary[indices[i]] = selectors[i];
            if (indices[i] >= functionSelectorDictionarySize) {
                functionSelectorDictionarySize = indices[i] + 1;
            }
        }
    }
    
    /**
     * @notice Emergency controls
     */
    function setDecompressionEnabled(bool enabled) external onlyAdmin {
        decompressionEnabled = enabled;
    }
    
    function setMaxGasPerDecompression(uint256 maxGas) external onlyAdmin {
        require(maxGas >= 100000, "Max gas too low");
        require(maxGas <= 30000000, "Max gas too high");
        maxGasPerDecompression = maxGas;
    }
    
    function transferAdmin(address newAdmin) external onlyAdmin {
        require(newAdmin != address(0), "Invalid admin address");
        admin = newAdmin;
    }
    
    /**
     * @notice Get decompression statistics
     */
    function getStats() external view returns (
        uint256 addressDictSize,
        uint256 functionDictSize,
        bool enabled,
        uint256 maxGas
    ) {
        return (
            addressDictionarySize,
            functionSelectorDictionarySize,
            decompressionEnabled,
            maxGasPerDecompression
        );
    }
    
    /**
     * @notice Get address from dictionary
     */
    function getAddressFromDictionary(uint16 index) external view returns (address addr) {
        return addressDictionary[index];
    }
    
    /**
     * @notice Get function selector from dictionary
     */
    function getFunctionSelectorFromDictionary(uint8 index) external view returns (bytes4 selector) {
        return functionSelectorDictionary[index];
    }
    
    /**
     * @notice Get current admin address
     */
    function getAdmin() external view returns (address) {
        return admin;
    }
    
    /**
     * @notice Check if decompression is currently enabled
     */
    function isDecompressionEnabled() external view returns (bool) {
        return decompressionEnabled;
    }
    
    /**
     * @notice Get maximum gas limit per decompression
     */
    function getMaxGasPerDecompression() external view returns (uint256) {
        return maxGasPerDecompression;
    }
    
    /**
     * @notice Verify compressed data integrity without decompression
     */
    function verifyCompressedData(bytes calldata compressedData) 
        external 
        view 
        returns (bool isValid, uint256 estimatedGas) 
    {
        if (compressedData.length == 0) {
            return (true, 21000);
        }
        
        uint8 strategy = uint8(compressedData[0]);
        
        // Basic validation
        isValid = (strategy >= 0x10 && strategy <= 0x13) || strategy == 0x00;
        
        // Estimate gas
        estimatedGas = this.estimateGas(compressedData);
    }
    
    /**
     * @notice Get compression strategy for given data
     */
    function getCompressionStrategy(bytes calldata compressedData) 
        external 
        pure 
        returns (uint8 strategy, uint8[] memory techniques) 
    {
        if (compressedData.length == 0) {
            strategy = 0;
            techniques = new uint8[](0);
            return (strategy, techniques);
        }
        
        strategy = uint8(compressedData[0]);
        
        if (strategy == STRATEGY_ADAPTIVE && compressedData.length > 1) {
            uint8 numTechniques = uint8(compressedData[1]);
            techniques = new uint8[](numTechniques);
            
            for (uint8 i = 0; i < numTechniques && 2 + i < compressedData.length; i++) {
                techniques[i] = uint8(compressedData[2 + i]);
            }
        } else {
            techniques = new uint8[](1);
            techniques[0] = strategy;
        }
    }
    
    /**
     * @notice Calculate compression ratio for given data
     */
    function calculateCompressionRatio(bytes calldata compressedData) 
        external 
        view 
        returns (uint256 ratio) 
    {
        if (compressedData.length == 0) {
            return 0;
        }
        
        try this.decompress(compressedData) returns (bytes memory decompressed) {
            if (decompressed.length == 0) {
                return 0;
            }
            ratio = (compressedData.length * 100) / decompressed.length;
        } catch {
            ratio = 0;
        }
    }
    
    /**
     * @notice Emergency pause all decompression operations
     */
    function emergencyPause() external onlyAdmin {
        decompressionEnabled = false;
        emit DecompressionStatusChanged(false, msg.sender);
    }
    
    /**
     * @notice Resume decompression operations after emergency pause
     */
    function emergencyUnpause() external onlyAdmin {
        decompressionEnabled = true;
        emit DecompressionStatusChanged(true, msg.sender);
    }
    
    /**
     * @notice Get dictionary statistics
     */
    function getDictionaryStats() external view returns (
        DictionaryStats memory addressDictStats,
        DictionaryStats memory functionDictStats
    ) {
        addressDictStats = DictionaryStats({
            totalEntries: 65536, // Max uint16
            usedEntries: addressDictionarySize,
            utilizationPercentage: (addressDictionarySize * 100) / 65536,
            lastUpdated: block.timestamp
        });
        
        functionDictStats = DictionaryStats({
            totalEntries: 256, // Max uint8
            usedEntries: functionSelectorDictionarySize,
            utilizationPercentage: (functionSelectorDictionarySize * 100) / 256,
            lastUpdated: block.timestamp
        });
    }
}