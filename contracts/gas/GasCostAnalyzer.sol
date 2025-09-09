// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "../ZeroDecompressor.sol";

/**
 * @title GasCostAnalyzer
 * @author ZeroCompress Team
 * @notice Contract for analyzing and optimizing gas costs of decompression
 * @dev Provides detailed gas cost analysis for different compression strategies
 */
contract GasCostAnalyzer {
    
    ZeroDecompressor public decompressor;
    
    // Gas cost tracking
    struct GasProfile {
        uint256 totalCalls;
        uint256 totalGasUsed;
        uint256 averageGas;
        uint256 minGas;
        uint256 maxGas;
        uint256 lastUpdated;
    }
    
    mapping(uint8 => GasProfile) public gasProfilesByStrategy;
    mapping(string => GasProfile) public gasProfilesByCategory;
    
    // Detailed gas breakdown
    struct DetailedGasUsage {
        uint256 baseGas;
        uint256 decompressionGas;
        uint256 outputWriteGas;
        uint256 validationGas;
        uint256 totalGas;
        uint8 strategy;
        uint256 inputSize;
        uint256 outputSize;
        uint256 timestamp;
    }
    
    DetailedGasUsage[] public gasAnalysisHistory;
    
    // Cost optimization recommendations
    struct OptimizationRecommendation {
        string category;
        string description;
        uint256 estimatedSavings;
        uint256 confidence; // 0-100
        bool implemented;
    }
    
    OptimizationRecommendation[] public optimizationRecommendations;
    
    event GasAnalysisCompleted(
        uint8 strategy,
        uint256 inputSize,
        uint256 outputSize,
        uint256 gasUsed,
        uint256 gasPerByte
    );
    
    event OptimizationIdentified(
        string category,
        string description,
        uint256 estimatedSavings
    );
    
    constructor(address _decompressor) {
        decompressor = ZeroDecompressor(_decompressor);
        _initializeRecommendations();
    }
    
    /**
     * @notice Analyze gas costs for a specific compressed data
     */
    function analyzeGasCosts(bytes calldata compressedData) 
        external 
        returns (DetailedGasUsage memory analysis) 
    {
        require(compressedData.length > 0, "Empty data");
        
        uint8 strategy = compressedData.length > 0 ? uint8(compressedData[0]) : 0;
        
        // Measure total gas
        uint256 gasStart = gasleft();
        bytes memory result = decompressor.decompress(compressedData);
        uint256 totalGas = gasStart - gasleft();
        
        // Create detailed analysis
        analysis = DetailedGasUsage({
            baseGas: 21000, // Approximate base transaction cost
            decompressionGas: totalGas - 21000,
            outputWriteGas: result.length * 20, // Approximate write cost
            validationGas: compressedData.length * 10, // Approximate validation cost
            totalGas: totalGas,
            strategy: strategy,
            inputSize: compressedData.length,
            outputSize: result.length,
            timestamp: block.timestamp
        });
        
        // Store analysis
        gasAnalysisHistory.push(analysis);
        
        // Update gas profiles
        _updateGasProfile(strategy, totalGas);
        
        // Calculate efficiency metrics
        uint256 gasPerByte = totalGas / compressedData.length;
        
        emit GasAnalysisCompleted(
            strategy,
            compressedData.length,
            result.length,
            totalGas,
            gasPerByte
        );
        
        // Check for optimization opportunities
        _checkOptimizationOpportunities(analysis);
    }
    
    /**
     * @notice Batch analyze multiple compressed data samples
     */
    function batchAnalyzeGasCosts(bytes[] calldata compressedDataArray) 
        external 
        returns (DetailedGasUsage[] memory analyses) 
    {
        require(compressedDataArray.length <= 50, "Batch too large");
        
        analyses = new DetailedGasUsage[](compressedDataArray.length);
        
        for (uint256 i = 0; i < compressedDataArray.length; i++) {
            // Use internal function to avoid external call overhead
            analyses[i] = _analyzeGasInternal(compressedDataArray[i]);
        }
        
        return analyses;
    }
    
    /**
     * @notice Internal gas analysis function
     */
    function _analyzeGasInternal(bytes calldata compressedData) 
        internal 
        returns (DetailedGasUsage memory analysis) 
    {
        uint8 strategy = compressedData.length > 0 ? uint8(compressedData[0]) : 0;
        
        uint256 gasStart = gasleft();
        bytes memory result = decompressor.decompress(compressedData);
        uint256 totalGas = gasStart - gasleft();
        
        analysis = DetailedGasUsage({
            baseGas: 21000,
            decompressionGas: totalGas - 21000,
            outputWriteGas: result.length * 20,
            validationGas: compressedData.length * 10,
            totalGas: totalGas,
            strategy: strategy,
            inputSize: compressedData.length,
            outputSize: result.length,
            timestamp: block.timestamp
        });
        
        gasAnalysisHistory.push(analysis);
        _updateGasProfile(strategy, totalGas);
    }
    
    /**
     * @notice Compare gas costs between different strategies
     */
    function compareStrategies() 
        external 
        view 
        returns (
            uint8[] memory strategies,
            uint256[] memory averageGas,
            uint256[] memory efficiency
        ) 
    {
        // Find all strategies with data
        uint256 count = 0;
        for (uint8 i = 0x10; i <= 0x13; i++) {
            if (gasProfilesByStrategy[i].totalCalls > 0) {
                count++;
            }
        }
        
        strategies = new uint8[](count);
        averageGas = new uint256[](count);
        efficiency = new uint256[](count);
        
        uint256 index = 0;
        for (uint8 i = 0x10; i <= 0x13; i++) {
            if (gasProfilesByStrategy[i].totalCalls > 0) {
                strategies[index] = i;
                averageGas[index] = gasProfilesByStrategy[i].averageGas;
                
                // Calculate efficiency as gas per successful decompression
                efficiency[index] = gasProfilesByStrategy[i].totalCalls > 0 
                    ? gasProfilesByStrategy[i].totalGasUsed / gasProfilesByStrategy[i].totalCalls
                    : 0;
                
                index++;
            }
        }
    }
    
    /**
     * @notice Get gas cost distribution analysis
     */
    function getGasCostDistribution() 
        external 
        view 
        returns (
            uint256[] memory gasRanges,
            uint256[] memory frequencies,
            uint256 totalSamples
        ) 
    {
        // Define gas ranges: 0-50k, 50-100k, 100-200k, 200-500k, 500k+
        gasRanges = new uint256[](5);
        gasRanges[0] = 50000;
        gasRanges[1] = 100000;
        gasRanges[2] = 200000;
        gasRanges[3] = 500000;
        gasRanges[4] = type(uint256).max;
        
        frequencies = new uint256[](5);
        totalSamples = gasAnalysisHistory.length;
        
        for (uint256 i = 0; i < totalSamples; i++) {
            uint256 gas = gasAnalysisHistory[i].totalGas;
            
            if (gas <= 50000) {
                frequencies[0]++;
            } else if (gas <= 100000) {
                frequencies[1]++;
            } else if (gas <= 200000) {
                frequencies[2]++;
            } else if (gas <= 500000) {
                frequencies[3]++;
            } else {
                frequencies[4]++;
            }
        }
    }
    
    /**
     * @notice Calculate gas efficiency metrics
     */
    function calculateEfficiencyMetrics() 
        external 
        view 
        returns (
            uint256 averageGasPerByte,
            uint256 averageCompressionRatio,
            uint256 gasEfficiencyScore
        ) 
    {
        require(gasAnalysisHistory.length > 0, "No analysis data");
        
        uint256 totalGasPerByte = 0;
        uint256 totalCompressionRatio = 0;
        uint256 validSamples = 0;
        
        for (uint256 i = 0; i < gasAnalysisHistory.length; i++) {
            DetailedGasUsage memory analysis = gasAnalysisHistory[i];
            
            if (analysis.inputSize > 0 && analysis.outputSize > 0) {
                totalGasPerByte += analysis.totalGas / analysis.inputSize;
                totalCompressionRatio += (analysis.inputSize * 100) / analysis.outputSize;
                validSamples++;
            }
        }
        
        if (validSamples > 0) {
            averageGasPerByte = totalGasPerByte / validSamples;
            averageCompressionRatio = totalCompressionRatio / validSamples;
            
            // Gas efficiency score: higher compression ratio with lower gas is better
            gasEfficiencyScore = (averageCompressionRatio * 1000) / averageGasPerByte;
        }
    }
    
    /**
     * @notice Estimate gas costs for different data sizes
     */
    function estimateGasForSizes(uint256[] calldata dataSizes) 
        external 
        view 
        returns (uint256[] memory estimatedGas) 
    {
        estimatedGas = new uint256[](dataSizes.length);
        
        // Use historical data to create a gas estimation model
        if (gasAnalysisHistory.length > 0) {
            uint256 totalGas = 0;
            uint256 totalSize = 0;
            
            for (uint256 i = 0; i < gasAnalysisHistory.length; i++) {
                totalGas += gasAnalysisHistory[i].totalGas;
                totalSize += gasAnalysisHistory[i].inputSize;
            }
            
            uint256 avgGasPerByte = totalSize > 0 ? totalGas / totalSize : 100;
            
            for (uint256 i = 0; i < dataSizes.length; i++) {
                estimatedGas[i] = 21000 + (dataSizes[i] * avgGasPerByte);
            }
        } else {
            // Fallback estimation without historical data
            for (uint256 i = 0; i < dataSizes.length; i++) {
                estimatedGas[i] = 21000 + (dataSizes[i] * 100); // 100 gas per byte estimate
            }
        }
    }
    
    /**
     * @notice Get optimization recommendations
     */
    function getOptimizationRecommendations() 
        external 
        view 
        returns (OptimizationRecommendation[] memory) 
    {
        return optimizationRecommendations;
    }
    
    /**
     * @notice Update gas profile for a strategy
     */
    function _updateGasProfile(uint8 strategy, uint256 gasUsed) internal {
        GasProfile storage profile = gasProfilesByStrategy[strategy];
        
        if (profile.totalCalls == 0) {
            profile.minGas = gasUsed;
            profile.maxGas = gasUsed;
        } else {
            if (gasUsed < profile.minGas) profile.minGas = gasUsed;
            if (gasUsed > profile.maxGas) profile.maxGas = gasUsed;
        }
        
        profile.totalCalls++;
        profile.totalGasUsed += gasUsed;
        profile.averageGas = profile.totalGasUsed / profile.totalCalls;
        profile.lastUpdated = block.timestamp;
    }
    
    /**
     * @notice Check for optimization opportunities
     */
    function _checkOptimizationOpportunities(DetailedGasUsage memory analysis) internal {
        // Check if gas usage is higher than expected
        if (analysis.totalGas > 200000) {
            emit OptimizationIdentified(
                "high_gas_usage",
                "Gas usage exceeds 200k - consider algorithm optimization",
                analysis.totalGas - 100000
            );
        }
        
        // Check compression efficiency
        if (analysis.outputSize > 0) {
            uint256 compressionRatio = (analysis.inputSize * 100) / analysis.outputSize;
            if (compressionRatio < 150) { // Less than 50% compression
                emit OptimizationIdentified(
                    "low_compression",
                    "Compression ratio below 50% - consider different strategy",
                    analysis.totalGas / 4
                );
            }
        }
        
        // Check if output writing is expensive
        if (analysis.outputWriteGas > analysis.decompressionGas / 2) {
            emit OptimizationIdentified(
                "expensive_output",
                "Output writing cost is high - consider memory optimization",
                analysis.outputWriteGas / 3
            );
        }
    }
    
    /**
     * @notice Initialize optimization recommendations
     */
    function _initializeRecommendations() internal {
        optimizationRecommendations.push(OptimizationRecommendation({
            category: "memory_optimization",
            description: "Pre-allocate output buffers to reduce memory expansion costs",
            estimatedSavings: 15000,
            confidence: 85,
            implemented: false
        }));
        
        optimizationRecommendations.push(OptimizationRecommendation({
            category: "assembly_optimization",
            description: "Use more assembly for critical loops in RLE decoding",
            estimatedSavings: 25000,
            confidence: 90,
            implemented: false
        }));
        
        optimizationRecommendations.push(OptimizationRecommendation({
            category: "strategy_selection",
            description: "Implement dynamic strategy selection based on data characteristics",
            estimatedSavings: 40000,
            confidence: 75,
            implemented: false
        }));
        
        optimizationRecommendations.push(OptimizationRecommendation({
            category: "batch_processing",
            description: "Optimize batch decompression with shared state",
            estimatedSavings: 30000,
            confidence: 80,
            implemented: false
        }));
    }
    
    /**
     * @notice Generate comprehensive gas report
     */
    function generateGasReport() 
        external 
        view 
        returns (
            string memory summary,
            uint256 totalAnalyses,
            uint256 averageGas,
            uint256 worstCaseGas,
            uint256 bestCaseGas
        ) 
    {
        totalAnalyses = gasAnalysisHistory.length;
        
        if (totalAnalyses == 0) {
            summary = "No gas analysis data available";
            return (summary, 0, 0, 0, 0);
        }
        
        uint256 totalGas = 0;
        worstCaseGas = 0;
        bestCaseGas = type(uint256).max;
        
        for (uint256 i = 0; i < totalAnalyses; i++) {
            uint256 gas = gasAnalysisHistory[i].totalGas;
            totalGas += gas;
            
            if (gas > worstCaseGas) worstCaseGas = gas;
            if (gas < bestCaseGas) bestCaseGas = gas;
        }
        
        averageGas = totalGas / totalAnalyses;
        
        summary = string(abi.encodePacked(
            "Gas Analysis Report: ",
            _toString(totalAnalyses),
            " samples, avg: ",
            _toString(averageGas),
            " gas"
        ));
    }
    
    /**
     * @notice Convert uint256 to string (simplified)
     */
    function _toString(uint256 value) internal pure returns (string memory) {
        if (value == 0) return "0";
        
        uint256 temp = value;
        uint256 digits;
        
        while (temp != 0) {
            digits++;
            temp /= 10;
        }
        
        bytes memory buffer = new bytes(digits);
        
        while (value != 0) {
            digits -= 1;
            buffer[digits] = bytes1(uint8(48 + uint256(value % 10)));
            value /= 10;
        }
        
        return string(buffer);
    }
    
    /**
     * @notice Clear analysis history (for testing)
     */
    function clearAnalysisHistory() external {
        delete gasAnalysisHistory;
        
        // Reset gas profiles
        for (uint8 i = 0x10; i <= 0x13; i++) {
            delete gasProfilesByStrategy[i];
        }
    }
    
    /**
     * @notice Get analysis history length
     */
    function getAnalysisHistoryLength() external view returns (uint256) {
        return gasAnalysisHistory.length;
    }
    
    /**
     * @notice Get specific analysis by index
     */
    function getAnalysis(uint256 index) external view returns (DetailedGasUsage memory) {
        require(index < gasAnalysisHistory.length, "Index out of bounds");
        return gasAnalysisHistory[index];
    }
}