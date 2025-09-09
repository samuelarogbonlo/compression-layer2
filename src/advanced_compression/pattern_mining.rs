use std::collections::HashMap;
use dashmap::DashMap;
use std::sync::Arc;

#[derive(Debug, Clone)]
pub struct TransactionPattern {
    pub pattern: Vec<u8>,
    pub frequency: u32,
    pub avg_compression: f32,
    pub contexts: Vec<PatternContext>,
}

#[derive(Debug, Clone)]
pub struct PatternContext {
    pub function_selector: [u8; 4],
    pub parameter_position: usize,
    pub transaction_type: TransactionType,
}

#[derive(Debug, Clone, PartialEq, Eq, Hash)]
pub enum TransactionType {
    TokenTransfer,
    DeFiSwap,
    Bridge,
    NFTTrade,
    Governance,
    Unknown,
}

pub struct CrossTransactionMiner {
    window_size: usize,
    min_pattern_length: usize,
    max_pattern_length: usize,
    min_frequency: u32,
    patterns: Arc<DashMap<Vec<u8>, TransactionPattern>>,
    
    // Advanced semantic mining
    semantic_patterns: HashMap<TransactionType, Vec<Vec<u8>>>,
    parameter_relationships: HashMap<[u8; 4], Vec<ParameterPattern>>,
    sequence_chains: HashMap<Vec<u8>, Vec<u8>>,
    
    // DeFi workflow patterns
    defi_workflows: HashMap<String, Vec<[u8; 4]>>,
}

#[derive(Debug, Clone)]
pub struct ParameterPattern {
    pub position: usize,
    pub pattern_type: ParameterType,
    pub common_values: Vec<Vec<u8>>,
    pub compression_ratio: f32,
}

#[derive(Debug, Clone)]
pub enum ParameterType {
    Address,
    Amount,
    Deadline,
    TokenId,
    Percentage,
    Generic,
}

impl CrossTransactionMiner {
    pub fn new(window_size: usize) -> Self {
        let mut defi_workflows = HashMap::new();
        
        // Common DeFi workflows
        defi_workflows.insert("uniswap_swap_flow".to_string(), vec![
            [0x09, 0x5e, 0xa7, 0xb3], // approve
            [0x38, 0xed, 0x17, 0x39], // swapExactTokensForTokens
        ]);
        
        defi_workflows.insert("compound_supply_flow".to_string(), vec![
            [0x09, 0x5e, 0xa7, 0xb3], // approve
            [0xa0, 0x71, 0x2d, 0x68], // mint
        ]);
        
        defi_workflows.insert("bridge_flow".to_string(), vec![
            [0x09, 0x5e, 0xa7, 0xb3], // approve
            [0x6b, 0xf6, 0xa4, 0x2d], // bridge
        ]);
        
        Self {
            window_size,
            min_pattern_length: 6,
            max_pattern_length: 256,
            min_frequency: 2,
            patterns: Arc::new(DashMap::new()),
            semantic_patterns: HashMap::new(),
            parameter_relationships: HashMap::new(),
            sequence_chains: HashMap::new(),
            defi_workflows,
        }
    }
    
    pub fn mine_patterns(&mut self, transactions: &[Vec<u8>]) -> Vec<TransactionPattern> {
        println!("🔍 Advanced Cross-Transaction Pattern Mining...");
        
        // Stage 1: Mine basic patterns
        self.mine_basic_patterns(transactions);
        
        // Stage 2: Mine semantic patterns
        self.mine_semantic_patterns(transactions);
        
        // Stage 3: Mine parameter relationships
        self.mine_parameter_relationships(transactions);
        
        // Stage 4: Mine DeFi workflow sequences
        self.mine_defi_workflows(transactions);
        
        // Return all discovered patterns
        self.patterns.iter().map(|entry| entry.value().clone()).collect()
    }
    
    fn mine_basic_patterns(&mut self, transactions: &[Vec<u8>]) {
        // Sliding window approach across transactions
        for window in transactions.windows(self.window_size) {
            for i in 0..window.len() {
                for j in (i + 1)..window.len() {
                    self.find_common_subsequences(&window[i], &window[j]);
                }
            }
        }
        
        // Also mine patterns within individual transactions
        for tx in transactions {
            self.mine_intra_transaction_patterns(tx);
        }
    }
    
    fn mine_semantic_patterns(&mut self, transactions: &[Vec<u8>]) {
        let mut type_groups: HashMap<TransactionType, Vec<&Vec<u8>>> = HashMap::new();
        
        // Group transactions by type
        for tx in transactions {
            let tx_type = self.classify_transaction(tx);
            type_groups.entry(tx_type).or_insert_with(Vec::new).push(tx);
        }
        
        // Mine patterns within each type
        for (tx_type, tx_group) in type_groups {
            let patterns = self.mine_type_specific_patterns(&tx_group);
            self.semantic_patterns.insert(tx_type, patterns);
        }
    }
    
    fn mine_parameter_relationships(&mut self, transactions: &[Vec<u8>]) {
        let mut function_params: HashMap<[u8; 4], Vec<Vec<Vec<u8>>>> = HashMap::new();
        
        // Extract parameters for each function
        for tx in transactions {
            if tx.len() >= 4 {
                let selector = [tx[0], tx[1], tx[2], tx[3]];
                let params = self.extract_parameters(tx);
                function_params.entry(selector).or_insert_with(Vec::new).push(params);
            }
        }
        
        // Analyze parameter patterns for each function
        for (selector, param_sets) in function_params {
            let patterns = self.analyze_parameter_patterns(&param_sets);
            self.parameter_relationships.insert(selector, patterns);
        }
    }
    
    fn mine_defi_workflows(&mut self, transactions: &[Vec<u8>]) {
        // Look for common DeFi workflow sequences
        for window in transactions.windows(10) { // 10-transaction workflow window
            for (_workflow_name, expected_sequence) in &self.defi_workflows {
                if let Some(compression_opportunity) = self.detect_workflow_pattern(window, expected_sequence) {
                    // Store workflow pattern for compression
                    self.sequence_chains.insert(
                        compression_opportunity.trigger,
                        compression_opportunity.prediction,
                    );
                }
            }
        }
    }
    
    fn find_common_subsequences(&mut self, tx1: &[u8], tx2: &[u8]) {
        for len in self.min_pattern_length..=self.max_pattern_length {
            if len > tx1.len() { break; }
            for i in 0..=(tx1.len() - len) {
                let pattern = &tx1[i..i + len];
                
                // Check if this pattern appears in tx2
                if self.contains_subsequence(tx2, pattern) {
                    self.record_pattern(pattern.to_vec());
                }
            }
        }
    }
    
    fn mine_intra_transaction_patterns(&mut self, tx: &[u8]) {
        // Find repeated patterns within a single transaction
        for len in self.min_pattern_length..=self.max_pattern_length {
            if len > tx.len() { break; }
            let mut pattern_counts = HashMap::new();
            
            for i in 0..=(tx.len() - len) {
                let pattern = &tx[i..i + len];
                *pattern_counts.entry(pattern.to_vec()).or_insert(0) += 1;
            }
            
            // Record patterns that appear multiple times
            for (pattern, count) in pattern_counts {
                if count >= 2 {
                    self.record_pattern_with_frequency(pattern, count as u32);
                }
            }
        }
    }
    
    fn classify_transaction(&self, tx: &[u8]) -> TransactionType {
        if tx.len() < 4 {
            return TransactionType::Unknown;
        }
        
        let selector = [tx[0], tx[1], tx[2], tx[3]];
        
        match selector {
            [0xa9, 0x05, 0x9c, 0xbb] => TransactionType::TokenTransfer, // transfer
            [0x38, 0xed, 0x17, 0x39] => TransactionType::DeFiSwap,      // swapExactTokensForTokens
            [0x6b, 0xf6, 0xa4, 0x2d] => TransactionType::Bridge,       // bridge
            [0x42, 0x84, 0x2e, 0x0e] => TransactionType::NFTTrade,     // safeTransferFrom
            [0x56, 0x78, 0x13, 0x94] => TransactionType::Governance,   // vote
            _ => TransactionType::Unknown,
        }
    }
    
    fn mine_type_specific_patterns(&self, transactions: &[&Vec<u8>]) -> Vec<Vec<u8>> {
        let mut patterns = Vec::new();
        
        // For each transaction type, look for specific patterns
        for tx_pair in transactions.windows(2) {
            if let Some(pattern) = self.extract_type_pattern(tx_pair[0], tx_pair[1]) {
                patterns.push(pattern);
            }
        }
        
        patterns
    }
    
    fn extract_parameters(&self, tx: &[u8]) -> Vec<Vec<u8>> {
        let mut params = Vec::new();
        
        if tx.len() > 4 {
            let data = &tx[4..];
            
            // Extract 32-byte parameters (standard EVM)
            for chunk in data.chunks_exact(32) {
                params.push(chunk.to_vec());
            }
        }
        
        params
    }
    
    fn analyze_parameter_patterns(&self, param_sets: &[Vec<Vec<u8>>]) -> Vec<ParameterPattern> {
        let mut patterns = Vec::new();
        
        if param_sets.is_empty() {
            return patterns;
        }
        
        let param_count = param_sets[0].len();
        
        for pos in 0..param_count {
            let values: Vec<&Vec<u8>> = param_sets.iter()
                .filter_map(|params| params.get(pos))
                .collect();
            
            if let Some(pattern) = self.analyze_parameter_position(&values, pos) {
                patterns.push(pattern);
            }
        }
        
        patterns
    }
    
    fn analyze_parameter_position(&self, values: &[&Vec<u8>], position: usize) -> Option<ParameterPattern> {
        if values.is_empty() {
            return None;
        }
        
        // Determine parameter type
        let param_type = self.classify_parameter_type(values);
        
        // Find common values
        let mut value_counts = HashMap::new();
        for value in values {
            *value_counts.entry((*value).clone()).or_insert(0) += 1;
        }
        
        let common_values: Vec<Vec<u8>> = value_counts.into_iter()
            .filter(|(_, count)| *count >= 3)
            .map(|(value, _)| value)
            .collect();
        
        if !common_values.is_empty() {
            Some(ParameterPattern {
                position,
                pattern_type: param_type,
                compression_ratio: self.calculate_compression_potential(&common_values),
                common_values,
            })
        } else {
            None
        }
    }
    
    fn classify_parameter_type(&self, values: &[&Vec<u8>]) -> ParameterType {
        // Heuristics to classify parameter types
        for value in values {
            if value.len() == 32 {
                // Check if it's an address (first 12 bytes zero)
                if value[0..12] == [0u8; 12] && value[12..32].iter().any(|&b| b != 0) {
                    return ParameterType::Address;
                }
                
                // Check if it's a large number (amount)
                if value[0..28] == [0u8; 28] {
                    return ParameterType::Amount;
                }
            }
        }
        
        ParameterType::Generic
    }
    
    fn detect_workflow_pattern(&self, window: &[Vec<u8>], expected_sequence: &[[u8; 4]]) -> Option<WorkflowCompressionOpportunity> {
        // Look for the expected sequence in the window
        let mut sequence_positions = Vec::new();
        
        for (i, tx) in window.iter().enumerate() {
            if tx.len() >= 4 {
                let selector = [tx[0], tx[1], tx[2], tx[3]];
                for (j, &expected_selector) in expected_sequence.iter().enumerate() {
                    if selector == expected_selector {
                        sequence_positions.push((i, j));
                    }
                }
            }
        }
        
        // Check if we have a complete sequence
        if self.is_complete_workflow_sequence(&sequence_positions, expected_sequence.len()) {
            Some(WorkflowCompressionOpportunity {
                trigger: expected_sequence[0].to_vec(),
                prediction: expected_sequence[1..].concat(),
            })
        } else {
            None
        }
    }
    
    fn is_complete_workflow_sequence(&self, positions: &[(usize, usize)], expected_length: usize) -> bool {
        // Check if we have all steps of the workflow in order
        positions.len() >= expected_length && 
        positions.windows(2).all(|w| w[0].0 < w[1].0) // Ordered by transaction position
    }
    
    fn contains_subsequence(&self, haystack: &[u8], needle: &[u8]) -> bool {
        haystack.windows(needle.len()).any(|window| window == needle)
    }
    
    fn record_pattern(&mut self, pattern: Vec<u8>) {
        self.record_pattern_with_frequency(pattern, 1);
    }
    
    fn record_pattern_with_frequency(&mut self, pattern: Vec<u8>, frequency: u32) {
        let mut entry = self.patterns.entry(pattern.clone()).or_insert_with(|| TransactionPattern {
            pattern: pattern.clone(),
            frequency: 0,
            avg_compression: 0.0,
            contexts: Vec::new(),
        });
        
        entry.frequency += frequency;
        entry.avg_compression = self.estimate_compression_ratio(&pattern, entry.frequency);
    }
    
    fn extract_type_pattern(&self, tx1: &[u8], tx2: &[u8]) -> Option<Vec<u8>> {
        // Extract patterns specific to transaction types
        if tx1.len() >= 8 && tx2.len() >= 8 {
            let pattern1 = &tx1[0..8];
            let pattern2 = &tx2[0..8];
            
            if pattern1 == pattern2 {
                Some(pattern1.to_vec())
            } else {
                None
            }
        } else {
            None
        }
    }
    
    fn calculate_compression_potential(&self, values: &[Vec<u8>]) -> f32 {
        if values.is_empty() {
            return 0.0;
        }
        
        let total_size: usize = values.iter().map(|v| v.len()).sum();
        let compressed_size = values.len() * 2; // Assume 2-byte indices
        
        (1.0 - (compressed_size as f32 / total_size as f32)) * 100.0
    }
    
    fn estimate_compression_ratio(&self, pattern: &[u8], frequency: u32) -> f32 {
        if frequency < self.min_frequency {
            return 0.0;
        }
        
        let original_size = pattern.len() * frequency as usize;
        let compressed_size = pattern.len() + (frequency as usize * 2); // Pattern + indices
        
        (1.0 - (compressed_size as f32 / original_size as f32)) * 100.0
    }
    
    pub fn compress_with_patterns(&self, data: &[u8], patterns: &[TransactionPattern]) -> Vec<u8> {
        let mut compressed = Vec::new();
        compressed.push(0x10); // Pattern compression marker
        
        let mut i = 0;
        while i < data.len() {
            let mut matched = false;
            
            // Try to match patterns (longest first)
            let mut sorted_patterns = patterns.to_vec();
            sorted_patterns.sort_by(|a, b| b.pattern.len().cmp(&a.pattern.len()));
            
            for pattern in &sorted_patterns {
                if i + pattern.pattern.len() <= data.len() && 
                   &data[i..i + pattern.pattern.len()] == pattern.pattern {
                    
                    // Found a match, encode it
                    compressed.push(0xFE); // Pattern match marker
                    compressed.extend_from_slice(&(pattern.pattern.len() as u16).to_be_bytes());
                    compressed.extend_from_slice(&pattern.pattern[0..4.min(pattern.pattern.len())]);
                    
                    i += pattern.pattern.len();
                    matched = true;
                    break;
                }
            }
            
            if !matched {
                compressed.push(data[i]);
                i += 1;
            }
        }
        
        compressed
    }
}

#[derive(Debug)]
struct WorkflowCompressionOpportunity {
    trigger: Vec<u8>,
    prediction: Vec<u8>,
}