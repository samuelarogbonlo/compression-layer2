// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

/**
 * @title IZeroDecompressor
 * @author ZeroCompress Team
 * @notice Interface for ZeroCompress on-chain decompression
 * @dev Defines the standard interface for L2 rollup decompression contracts
 */
interface IZeroDecompressor {
    
    // Events
    event DecompressionCompleted(
        uint256 originalSize,
        uint256 decompressedSize,
        uint8 strategy,
        uint256 gasUsed
    );
    
    event DecompressionError(
        string reason,
        uint256 position,
        uint8 marker
    );
    
    event AddressDictionaryUpdated(
        uint16[] indices,
        address[] addresses,
        uint256 newSize
    );
    
    event FunctionSelectorDictionaryUpdated(
        uint8[] indices,
        bytes4[] selectors,
        uint256 newSize
    );
    
    event AdminTransferred(
        address indexed previousAdmin,
        address indexed newAdmin
    );
    
    event DecompressionStatusChanged(
        bool enabled,
        address indexed admin
    );
    
    event GasLimitUpdated(
        uint256 previousLimit,
        uint256 newLimit,
        address indexed admin
    );
    
    // Errors
    error DecompressionDisabled();
    error InvalidCompressedData();
    error GasLimitExceeded();
    error DictionaryNotFound();
    error UnauthorizedAccess();
    error InvalidGasLimit();
    error InvalidAdminAddress();
    error ArrayLengthMismatch();
    error BatchSizeTooLarge();
    
    /**
     * @notice Main decompression function
     * @param compressedData The compressed data to decompress
     * @return decompressedData The decompressed data
     */
    function decompress(bytes calldata compressedData) 
        external 
        view 
        returns (bytes memory decompressedData);
    
    /**
     * @notice Batch decompress multiple compressed data chunks
     * @param compressedChunks Array of compressed data
     * @return decompressedChunks Array of decompressed data
     */
    function batchDecompress(bytes[] calldata compressedChunks) 
        external 
        view 
        returns (bytes[] memory decompressedChunks);
    
    /**
     * @notice Estimate gas cost for decompression
     * @param compressedData The compressed data to analyze
     * @return estimatedGas Estimated gas cost for decompression
     */
    function estimateGas(bytes calldata compressedData) 
        external 
        view 
        returns (uint256 estimatedGas);
    
    /**
     * @notice Update address dictionary (admin only)
     * @param indices Array of dictionary indices
     * @param addresses Array of addresses
     */
    function updateAddressDictionary(
        uint16[] calldata indices, 
        address[] calldata addresses
    ) external;
    
    /**
     * @notice Update function selector dictionary (admin only)
     * @param indices Array of dictionary indices
     * @param selectors Array of function selectors
     */
    function updateFunctionSelectorDictionary(
        uint8[] calldata indices,
        bytes4[] calldata selectors
    ) external;
    
    /**
     * @notice Get address from dictionary
     * @param index Dictionary index
     * @return addr Address at the given index
     */
    function getAddressFromDictionary(uint16 index) 
        external 
        view 
        returns (address addr);
    
    /**
     * @notice Get function selector from dictionary
     * @param index Dictionary index
     * @return selector Function selector at the given index
     */
    function getFunctionSelectorFromDictionary(uint8 index) 
        external 
        view 
        returns (bytes4 selector);
    
    /**
     * @notice Get decompression statistics
     * @return addressDictSize Size of address dictionary
     * @return functionDictSize Size of function selector dictionary
     * @return enabled Whether decompression is enabled
     * @return maxGas Maximum gas per decompression
     */
    function getStats() external view returns (
        uint256 addressDictSize,
        uint256 functionDictSize,
        bool enabled,
        uint256 maxGas
    );
    
    /**
     * @notice Get current admin address
     * @return admin Current admin address
     */
    function getAdmin() external view returns (address admin);
    
    /**
     * @notice Check if decompression is currently enabled
     * @return enabled True if decompression is enabled
     */
    function isDecompressionEnabled() external view returns (bool enabled);
    
    /**
     * @notice Get maximum gas limit per decompression
     * @return maxGas Maximum gas limit
     */
    function getMaxGasPerDecompression() external view returns (uint256 maxGas);
    
    /**
     * @notice Enable or disable decompression (admin only)
     * @param enabled New decompression status
     */
    function setDecompressionEnabled(bool enabled) external;
    
    /**
     * @notice Set maximum gas limit per decompression (admin only)
     * @param maxGas New maximum gas limit
     */
    function setMaxGasPerDecompression(uint256 maxGas) external;
    
    /**
     * @notice Transfer admin rights (admin only)
     * @param newAdmin New admin address
     */
    function transferAdmin(address newAdmin) external;
    
    /**
     * @notice Verify compressed data integrity without decompression
     * @param compressedData The compressed data to verify
     * @return isValid True if data format is valid
     * @return estimatedGas Estimated gas for decompression
     */
    function verifyCompressedData(bytes calldata compressedData) 
        external 
        view 
        returns (bool isValid, uint256 estimatedGas);
    
    /**
     * @notice Get compression strategy for given data
     * @param compressedData The compressed data to analyze
     * @return strategy Compression strategy used (0x10-0x13)
     * @return techniques Array of compression techniques used
     */
    function getCompressionStrategy(bytes calldata compressedData) 
        external 
        pure 
        returns (uint8 strategy, uint8[] memory techniques);
    
    /**
     * @notice Calculate compression ratio for given data
     * @param compressedData The compressed data
     * @return ratio Compression ratio as percentage (0-100)
     */
    function calculateCompressionRatio(bytes calldata compressedData) 
        external 
        view 
        returns (uint256 ratio);
    
    /**
     * @notice Emergency pause all decompression operations (admin only)
     */
    function emergencyPause() external;
    
    /**
     * @notice Resume decompression operations after emergency pause (admin only)
     */
    function emergencyUnpause() external;
    
    /**
     * @notice Get dictionary statistics
     * @return addressDictStats Address dictionary usage statistics
     * @return functionDictStats Function selector dictionary usage statistics
     */
    function getDictionaryStats() external view returns (
        DictionaryStats memory addressDictStats,
        DictionaryStats memory functionDictStats
    );
}

/**
 * @title Dictionary usage statistics
 */
struct DictionaryStats {
    uint256 totalEntries;
    uint256 usedEntries;
    uint256 utilizationPercentage;
    uint256 lastUpdated;
}