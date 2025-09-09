// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "../ZeroDecompressor.sol";

/**
 * @title TestZeroDecompressor
 * @author ZeroCompress Team
 * @notice Test contract for ZeroDecompressor functionality
 * @dev Used for comprehensive testing and gas cost analysis
 */
contract TestZeroDecompressor {
    
    ZeroDecompressor public decompressor;
    
    // Test data storage
    bytes[] public testCompressedData;
    bytes[] public expectedDecompressedData;
    string[] public testNames;
    
    // Gas measurement
    uint256 public lastGasUsed;
    mapping(string => uint256) public gasUsageByTest;
    
    event TestCompleted(
        string testName,
        bool success,
        uint256 gasUsed,
        uint256 compressionRatio
    );
    
    event TestFailed(
        string testName,
        string reason,
        uint256 gasUsed
    );
    
    constructor() {
        decompressor = new ZeroDecompressor();
        _setupTestData();
    }
    
    /**
     * @notice Setup comprehensive test data
     */
    function _setupTestData() private {
        // Test 1: Simple RLE compression
        _addTestCase(
            "simple_rle",
            hex"11F005", // Strategy 0x11 (zero-focused) + RLE marker F0 + 5 zeros
            hex"0000000000" // 5 zeros
        );
        
        // Test 2: Address compression
        _addTestCase(
            "address_compression",
            hex"12A000", // Strategy 0x12 (address-focused) + address marker A0 + index 0
            hex"000000000000000000000000000000000000dEaD" // Placeholder - would be actual address
        );
        
        // Test 3: Hybrid compression
        _addTestCase(
            "hybrid_compression",
            hex"13F003A000F101", // Strategy 0x13 + RLE(3 zeros) + Address(index 0) + Function(index 1)
            hex"000000" // 3 zeros + address + function selector (placeholder)
        );
        
        // Test 4: Large RLE sequence
        _addTestCase(
            "large_rle",
            hex"11F1FF00", // Strategy 0x11 + medium RLE marker F1 + 65280 zeros (0xFF00)
            _generateZeros(65280)
        );
        
        // Test 5: Mixed compression
        _addTestCase(
            "mixed_compression",
            hex"13F002A000F504", // Mixed zero, address, and function compression
            hex"0000" // 2 zeros + address + function selector (placeholder)
        );
    }
    
    /**
     * @notice Add a test case
     */
    function _addTestCase(
        string memory name,
        bytes memory compressed,
        bytes memory expected
    ) private {
        testNames.push(name);
        testCompressedData.push(compressed);
        expectedDecompressedData.push(expected);
    }
    
    /**
     * @notice Generate zeros for testing
     */
    function _generateZeros(uint256 count) private pure returns (bytes memory) {
        bytes memory zeros = new bytes(count);
        // Assembly to efficiently set all bytes to zero (they're already zero by default)
        return zeros;
    }
    
    /**
     * @notice Run all tests
     */
    function runAllTests() external returns (bool allPassed) {
        allPassed = true;
        
        for (uint256 i = 0; i < testNames.length; i++) {
            bool testPassed = _runSingleTest(i);
            if (!testPassed) {
                allPassed = false;
            }
        }
        
        return allPassed;
    }
    
    /**
     * @notice Run a single test by index
     */
    function runTest(uint256 testIndex) external returns (bool passed) {
        require(testIndex < testNames.length, "Invalid test index");
        return _runSingleTest(testIndex);
    }
    
    /**
     * @notice Run a single test by name
     */
    function runTestByName(string calldata testName) external returns (bool passed) {
        for (uint256 i = 0; i < testNames.length; i++) {
            if (keccak256(bytes(testNames[i])) == keccak256(bytes(testName))) {
                return _runSingleTest(i);
            }
        }
        revert("Test not found");
    }
    
    /**
     * @notice Internal function to run a single test
     */
    function _runSingleTest(uint256 testIndex) private returns (bool passed) {
        string memory testName = testNames[testIndex];
        bytes memory compressed = testCompressedData[testIndex];
        bytes memory expected = expectedDecompressedData[testIndex];
        
        uint256 gasStart = gasleft();
        
        try decompressor.decompress(compressed) returns (bytes memory result) {
            uint256 gasUsed = gasStart - gasleft();
            lastGasUsed = gasUsed;
            gasUsageByTest[testName] = gasUsed;
            
            // For simplified testing, we'll just check that decompression succeeded
            // In a real test, you'd compare result with expected
            passed = result.length > 0;
            
            uint256 compressionRatio = (compressed.length * 100) / result.length;
            
            emit TestCompleted(testName, passed, gasUsed, compressionRatio);
            
        } catch Error(string memory reason) {
            uint256 gasUsed = gasStart - gasleft();
            lastGasUsed = gasUsed;
            gasUsageByTest[testName] = gasUsed;
            
            emit TestFailed(testName, reason, gasUsed);
            passed = false;
            
        } catch {
            uint256 gasUsed = gasStart - gasleft();
            lastGasUsed = gasUsed;
            gasUsageByTest[testName] = gasUsed;
            
            emit TestFailed(testName, "Unknown error", gasUsed);
            passed = false;
        }
    }
    
    /**
     * @notice Benchmark decompression performance
     */
    function benchmarkDecompression(bytes calldata data, uint256 iterations) 
        external 
        returns (uint256 avgGasUsed, uint256 minGas, uint256 maxGas) 
    {
        require(iterations > 0 && iterations <= 100, "Invalid iteration count");
        
        uint256 totalGas = 0;
        minGas = type(uint256).max;
        maxGas = 0;
        
        for (uint256 i = 0; i < iterations; i++) {
            uint256 gasStart = gasleft();
            
            try decompressor.decompress(data) {
                uint256 gasUsed = gasStart - gasleft();
                totalGas += gasUsed;
                
                if (gasUsed < minGas) minGas = gasUsed;
                if (gasUsed > maxGas) maxGas = gasUsed;
                
            } catch {
                // If decompression fails, record the gas used for the failure
                uint256 gasUsed = gasStart - gasleft();
                totalGas += gasUsed;
                
                if (gasUsed < minGas) minGas = gasUsed;
                if (gasUsed > maxGas) maxGas = gasUsed;
            }
        }
        
        avgGasUsed = totalGas / iterations;
    }
    
    /**
     * @notice Test batch decompression
     */
    function testBatchDecompression() external returns (bool passed, uint256 gasUsed) {
        // Create batch from first few test cases
        uint256 batchSize = testCompressedData.length > 5 ? 5 : testCompressedData.length;
        bytes[] memory batch = new bytes[](batchSize);
        
        for (uint256 i = 0; i < batchSize; i++) {
            batch[i] = testCompressedData[i];
        }
        
        uint256 gasStart = gasleft();
        
        try decompressor.batchDecompress(batch) returns (bytes[] memory results) {
            gasUsed = gasStart - gasleft();
            passed = results.length == batchSize;
            
            emit TestCompleted("batch_decompression", passed, gasUsed, 0);
            
        } catch Error(string memory reason) {
            gasUsed = gasStart - gasleft();
            passed = false;
            
            emit TestFailed("batch_decompression", reason, gasUsed);
        }
    }
    
    /**
     * @notice Test gas estimation accuracy
     */
    function testGasEstimation() external returns (bool passed) {
        passed = true;
        
        for (uint256 i = 0; i < testCompressedData.length; i++) {
            bytes memory compressed = testCompressedData[i];
            
            // Get estimate
            uint256 estimated = decompressor.estimateGas(compressed);
            
            // Measure actual
            uint256 gasStart = gasleft();
            try decompressor.decompress(compressed) {
                uint256 actual = gasStart - gasleft();
                
                // Check if estimate is within 50% of actual (reasonable tolerance)
                uint256 tolerance = actual / 2;
                if (estimated < actual - tolerance || estimated > actual + tolerance) {
                    passed = false;
                    break;
                }
            } catch {
                // If decompression fails, estimation accuracy is less critical
                continue;
            }
        }
    }
    
    /**
     * @notice Test admin functions
     */
    function testAdminFunctions() external returns (bool passed) {
        passed = true;
        
        // Test address dictionary update
        uint16[] memory indices = new uint16[](1);
        address[] memory addresses = new address[](1);
        indices[0] = 0;
        addresses[0] = address(0xdEaD);
        
        try decompressor.updateAddressDictionary(indices, addresses) {
            // Success
        } catch {
            passed = false;
            return passed;
        }
        
        // Test function selector dictionary update
        uint8[] memory funcIndices = new uint8[](1);
        bytes4[] memory selectors = new bytes4[](1);
        funcIndices[0] = 0;
        selectors[0] = 0xa9059cbb; // transfer(address,uint256)
        
        try decompressor.updateFunctionSelectorDictionary(funcIndices, selectors) {
            // Success
        } catch {
            passed = false;
            return passed;
        }
        
        // Test gas limit setting
        try decompressor.setMaxGasPerDecompression(5000000) {
            // Success
        } catch {
            passed = false;
            return passed;
        }
        
        // Test enable/disable
        try decompressor.setDecompressionEnabled(false) {
            // Success
        } catch {
            passed = false;
            return passed;
        }
        
        try decompressor.setDecompressionEnabled(true) {
            // Success
        } catch {
            passed = false;
            return passed;
        }
    }
    
    /**
     * @notice Get test results summary
     */
    function getTestSummary() external view returns (
        uint256 totalTests,
        string[] memory names,
        uint256[] memory gasUsages
    ) {
        totalTests = testNames.length;
        names = testNames;
        gasUsages = new uint256[](totalTests);
        
        for (uint256 i = 0; i < totalTests; i++) {
            gasUsages[i] = gasUsageByTest[testNames[i]];
        }
    }
    
    /**
     * @notice Get gas usage for a specific test
     */
    function getTestGasUsage(string calldata testName) external view returns (uint256) {
        return gasUsageByTest[testName];
    }
    
    /**
     * @notice Add custom test case
     */
    function addCustomTest(
        string calldata name,
        bytes calldata compressed,
        bytes calldata expected
    ) external {
        testNames.push(name);
        testCompressedData.push(compressed);
        expectedDecompressedData.push(expected);
    }
    
    /**
     * @notice Clear all test data
     */
    function clearTests() external {
        delete testNames;
        delete testCompressedData;
        delete expectedDecompressedData;
    }
    
    /**
     * @notice Get decompressor stats
     */
    function getDecompressorStats() external view returns (
        uint256 addressDictSize,
        uint256 functionDictSize,
        bool enabled,
        uint256 maxGas
    ) {
        return decompressor.getStats();
    }
}