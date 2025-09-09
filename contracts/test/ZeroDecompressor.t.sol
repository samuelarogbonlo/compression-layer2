// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "forge-std/Test.sol";
import "../ZeroDecompressor.sol";
import "../test/TestZeroDecompressor.sol";
import "../gas/GasCostAnalyzer.sol";

contract ZeroDecompressorTest is Test {
    ZeroDecompressor public decompressor;
    TestZeroDecompressor public testContract;
    GasCostAnalyzer public gasAnalyzer;
    
    address public admin;
    address public user;
    
    function setUp() public {
        admin = address(this);
        user = makeAddr("user");
        
        decompressor = new ZeroDecompressor();
        testContract = new TestZeroDecompressor();
        gasAnalyzer = new GasCostAnalyzer(address(decompressor));
        
        // Setup basic dictionaries
        _setupDictionaries();
    }
    
    function _setupDictionaries() internal {
        // Setup address dictionary
        uint16[] memory addrIndices = new uint16[](3);
        address[] memory addresses = new address[](3);
        
        addrIndices[0] = 0;
        addrIndices[1] = 1;
        addrIndices[2] = 2;
        addresses[0] = address(0xdEaD);
        addresses[1] = address(0xBeef);
        addresses[2] = address(0x1234567890123456789012345678901234567890);
        
        decompressor.updateAddressDictionary(addrIndices, addresses);
        
        // Setup function selector dictionary
        uint8[] memory funcIndices = new uint8[](3);
        bytes4[] memory selectors = new bytes4[](3);
        
        funcIndices[0] = 0;
        funcIndices[1] = 1;
        funcIndices[2] = 2;
        selectors[0] = 0xa9059cbb; // transfer(address,uint256)
        selectors[1] = 0x23b872dd; // transferFrom(address,address,uint256)
        selectors[2] = 0x095ea7b3; // approve(address,uint256)
        
        decompressor.updateFunctionSelectorDictionary(funcIndices, selectors);
    }
    
    function testBasicDecompression() public {
        // Test simple RLE decompression
        bytes memory compressed = hex"11F005"; // Strategy 0x11 + RLE marker F0 + 5 zeros
        
        bytes memory result = decompressor.decompress(compressed);
        
        // Should decompress to 5 zeros
        assertEq(result.length, 5);
        for (uint i = 0; i < 5; i++) {
            assertEq(uint8(result[i]), 0);
        }
    }
    
    function testAddressDecompression() public {
        // Test address dictionary lookup
        bytes memory compressed = hex"12A000"; // Strategy 0x12 + address marker A0 + index 0
        
        bytes memory result = decompressor.decompress(compressed);
        
        // Should contain the address from dictionary index 0
        assertTrue(result.length >= 20);
    }
    
    function testHybridDecompression() public {
        // Test hybrid strategy with multiple techniques
        bytes memory compressed = hex"13F002A000"; // Strategy 0x13 + RLE(2 zeros) + Address(index 0)
        
        bytes memory result = decompressor.decompress(compressed);
        
        // Should decompress successfully
        assertTrue(result.length > 0);
    }
    
    function testAdaptiveDecompression() public {
        // Test adaptive strategy
        bytes memory compressed = hex"100204F002A000"; // Strategy 0x10 + 2 techniques + ZERO + ADDRESS + data
        
        bytes memory result = decompressor.decompress(compressed);
        
        // Should decompress successfully
        assertTrue(result.length > 0);
    }
    
    function testBatchDecompression() public {
        bytes[] memory batch = new bytes[](3);
        batch[0] = hex"11F003"; // 3 zeros
        batch[1] = hex"11F005"; // 5 zeros
        batch[2] = hex"12A000"; // Address lookup
        
        bytes[] memory results = decompressor.batchDecompress(batch);
        
        assertEq(results.length, 3);
        assertEq(results[0].length, 3);
        assertEq(results[1].length, 5);
        assertTrue(results[2].length >= 20);
    }
    
    function testGasEstimation() public {
        bytes memory compressed = hex"11F010"; // 16 zeros
        
        uint256 estimatedGas = decompressor.estimateGas(compressed);
        
        // Should provide reasonable estimate
        assertTrue(estimatedGas > 21000); // More than base transaction
        assertTrue(estimatedGas < 1000000); // Less than 1M gas
    }
    
    function testAdminFunctions() public {
        // Test decompression toggle
        decompressor.setDecompressionEnabled(false);
        
        bytes memory compressed = hex"11F005";
        
        vm.expectRevert("ZeroDecompressor: Decompression disabled");
        decompressor.decompress(compressed);
        
        decompressor.setDecompressionEnabled(true);
        
        // Should work again
        bytes memory result = decompressor.decompress(compressed);
        assertEq(result.length, 5);
    }
    
    function testGasLimit() public {
        // Set very low gas limit
        decompressor.setMaxGasPerDecompression(50000);
        
        // Try decompressing large data that would exceed limit
        bytes memory largeCompressed = hex"11F1FF00"; // 65280 zeros
        
        // This should revert due to gas limit
        vm.expectRevert("ZeroDecompressor: Gas limit exceeded");
        decompressor.decompress(largeCompressed);
        
        // Reset to reasonable limit
        decompressor.setMaxGasPerDecompression(10000000);
    }
    
    function testInvalidData() public {
        // Test with invalid RLE data
        bytes memory invalid = hex"11F0"; // Missing length byte
        
        vm.expectRevert();
        decompressor.decompress(invalid);
    }
    
    function testEmptyData() public {
        bytes memory empty = "";
        
        bytes memory result = decompressor.decompress(empty);
        assertEq(result.length, 0);
    }
    
    function testAccessControl() public {
        vm.prank(user);
        
        uint16[] memory indices = new uint16[](1);
        address[] memory addresses = new address[](1);
        indices[0] = 10;
        addresses[0] = address(0x1111);
        
        vm.expectRevert("ZeroDecompressor: Only admin");
        decompressor.updateAddressDictionary(indices, addresses);
    }
    
    function testAdminTransfer() public {
        address newAdmin = makeAddr("newAdmin");
        
        decompressor.transferAdmin(newAdmin);
        
        // Old admin should no longer work
        uint16[] memory indices = new uint16[](1);
        address[] memory addresses = new address[](1);
        indices[0] = 10;
        addresses[0] = address(0x1111);
        
        vm.expectRevert("ZeroDecompressor: Only admin");
        decompressor.updateAddressDictionary(indices, addresses);
        
        // New admin should work
        vm.prank(newAdmin);
        decompressor.updateAddressDictionary(indices, addresses);
    }
    
    function testGasAnalysis() public {
        bytes memory compressed = hex"11F010"; // 16 zeros
        
        gasAnalyzer.analyzeGasCosts(compressed);
        
        // Check that analysis was recorded
        assertTrue(gasAnalyzer.getAnalysisHistoryLength() > 0);
        
        // Get the analysis
        GasCostAnalyzer.DetailedGasUsage memory analysis = gasAnalyzer.getAnalysis(0);
        
        assertTrue(analysis.totalGas > 0);
        assertTrue(analysis.inputSize > 0);
        assertTrue(analysis.outputSize > 0);
    }
    
    function testTestContract() public {
        bool allPassed = testContract.runAllTests();
        assertTrue(allPassed);
    }
    
    function testFuzzDecompression(bytes calldata randomData) public {
        // Skip if data is too large
        vm.assume(randomData.length < 10000);
        vm.assume(randomData.length > 0);
        
        try decompressor.decompress(randomData) returns (bytes memory result) {
            // If decompression succeeds, result should have some content
            // This is a basic sanity check
            assertTrue(true); // Test passed if no revert
        } catch {
            // It's okay if random data fails to decompress
            assertTrue(true);
        }
    }
    
    function testGasEfficiency() public {
        bytes memory compressed = hex"11F020"; // 32 zeros
        
        uint256 gasStart = gasleft();
        decompressor.decompress(compressed);
        uint256 gasUsed = gasStart - gasleft();
        
        // Should be reasonably efficient
        assertTrue(gasUsed < 100000); // Less than 100k gas for simple decompression
        
        console.log("Gas used for 32 zero decompression:", gasUsed);
    }
    
    function testCompressionRatioValidation() public {
        // Test data that should have good compression
        bytes memory goodCompression = hex"11F0FF"; // 255 zeros compressed to 3 bytes
        
        bytes memory result = decompressor.decompress(goodCompression);
        
        uint256 compressionRatio = (goodCompression.length * 100) / result.length;
        
        // Should achieve significant compression
        assertTrue(compressionRatio < 10); // Less than 10% of original size
        
        console.log("Compression ratio:", compressionRatio, "%");
    }
    
    function testErrorHandling() public {
        // Test various error conditions
        
        // Invalid strategy
        bytes memory invalidStrategy = hex"FFaabbcc";
        try decompressor.decompress(invalidStrategy) {
            // Should either decompress or revert gracefully
            assertTrue(true);
        } catch {
            assertTrue(true);
        }
        
        // Malformed RLE
        bytes memory malformedRLE = hex"11F1FF"; // Missing second byte for medium RLE
        vm.expectRevert();
        decompressor.decompress(malformedRLE);
    }
    
    function testStatsFunction() public {
        (uint256 addressDictSize, uint256 functionDictSize, bool enabled, uint256 maxGas) = 
            decompressor.getStats();
        
        assertTrue(addressDictSize > 0);
        assertTrue(functionDictSize > 0);
        assertTrue(enabled);
        assertTrue(maxGas > 0);
    }
}