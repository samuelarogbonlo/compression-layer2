use std::collections::HashMap;
use crate::Transaction;
use crate::semantic_templates::SemanticTemplateDatabase;

#[derive(Clone)]
pub struct BatchAnalyzer {
    // Value dictionary for 32-byte chunks (from 62.5% algorithm)
    value_dictionary: HashMap<Vec<u8>, u16>,
    value_frequencies: HashMap<Vec<u8>, u32>,
    
    // Function templates for DeFi operations
    function_templates: HashMap<String, FunctionTemplate>,
    
    // Cross-transaction patterns
    sequence_patterns: HashMap<Vec<u8>, Vec<u8>>,
    address_patterns: HashMap<String, Vec<String>>,
    
    // Statistics
    dict_size: usize,
    template_count: usize,
}

#[derive(Debug, Clone)]
pub struct FunctionTemplate {
    pub name: String,
    pub parameter_types: Vec<String>,
    pub frequency: u32,
}

impl BatchAnalyzer {
    pub fn new() -> Self {
        Self {
            value_dictionary: HashMap::new(),
            value_frequencies: HashMap::new(),
            function_templates: HashMap::new(), // Start empty - will be populated by semantic integration
            sequence_patterns: HashMap::new(),
            address_patterns: HashMap::new(),
            dict_size: 0,
            template_count: 0,
        }
    }
    
    // NEW METHOD: Integrate 500+ semantic templates
    pub fn integrate_semantic_templates(&mut self, semantic_db: &SemanticTemplateDatabase) {
        println!("🔧 Integrating semantic templates into batch analyzer...");
        
        // Copy all semantic templates
        for (selector, template) in semantic_db.get_all_templates() {
            self.function_templates.insert(selector.clone(), template.clone());
        }
        
        println!("✅ Integrated {} semantic templates", self.function_templates.len());
    }

    pub fn analyze_batch(&mut self, transactions: &[Transaction]) -> Result<(), Box<dyn std::error::Error>> {
        println!("🔍 Stage 1: Building enhanced value dictionary...");
        self.build_value_dictionary(transactions)?;
        
        println!("🔍 Stage 2: Analyzing function patterns with semantic templates...");
        self.analyze_function_patterns_enhanced(transactions)?;
        
        println!("🔍 Stage 3: Mining enhanced cross-transaction sequences...");
        self.mine_sequence_patterns_enhanced(transactions)?;
        
        println!("🔍 Stage 4: Building address relationships...");
        self.build_address_patterns(transactions)?;
        
        self.finalize_analysis();
        Ok(())
    }
    
    fn build_value_dictionary(&mut self, transactions: &[Transaction]) -> Result<(), Box<dyn std::error::Error>> {
        // Enhanced frequency counting with semantic awareness
        for tx in transactions {
            if let Ok(tx_bytes) = self.hex_to_bytes(&tx.input) {
                if tx_bytes.len() >= 4 {
                    // Skip function selector, analyze parameters
                    let params = &tx_bytes[4..];
                    
                    // Extract 32-byte chunks (standard EVM word size)
                    for chunk in params.chunks_exact(32) {
                        let chunk_vec = chunk.to_vec();
                        *self.value_frequencies.entry(chunk_vec).or_insert(0) += 1;
                    }
                    
                    // ENHANCEMENT: Also extract 20-byte address patterns
                    for chunk in params.chunks_exact(32) {
                        // Check if this is a padded address (first 12 bytes zero)
                        if chunk.len() == 32 && &chunk[0..12] == &[0u8; 12] {
                            let addr_chunk = chunk[12..32].to_vec();
                            *self.value_frequencies.entry(addr_chunk).or_insert(0) += 2; // Weight addresses higher
                        }
                    }
                }
            }
        }
        
        // Build enhanced dictionary with better thresholding
        let mut frequent_values: Vec<_> = self.value_frequencies
            .iter()
            .filter(|(_, &freq)| freq >= 2) // Lower threshold for more patterns
            .collect();
        
        // Sort by frequency (most common first)
        frequent_values.sort_by(|a, b| b.1.cmp(a.1));
        
        // Take top 100,000 values (expand dictionary size)
        for (idx, (value, _)) in frequent_values.iter().take(100_000).enumerate() {
            self.value_dictionary.insert(value.to_vec(), idx as u16);
        }
        
        self.dict_size = self.value_dictionary.len();
        println!("📊 Built enhanced dictionary with {} entries", self.dict_size);
        
        Ok(())
    }
    
    // ENHANCED: Function pattern analysis with semantic templates
    fn analyze_function_patterns_enhanced(&mut self, transactions: &[Transaction]) -> Result<(), Box<dyn std::error::Error>> {
        let mut function_counts = HashMap::new();
        let mut template_matches = 0;
        
        for tx in transactions {
            if let Ok(tx_bytes) = self.hex_to_bytes(&tx.input) {
                if tx_bytes.len() >= 4 {
                    let selector = hex::encode(&tx_bytes[0..4]);
                    *function_counts.entry(selector.clone()).or_insert(0) += 1;
                    
                    // Update template frequency if we have this function
                    if let Some(template) = self.function_templates.get_mut(&selector) {
                        template.frequency += 1;
                        template_matches += 1;
                    }
                }
            }
        }
        
        // Add new high-frequency functions as generic templates (lower threshold)
        let mut new_functions: Vec<_> = function_counts
            .iter()
            .filter(|(selector, &count)| count >= 10 && !self.function_templates.contains_key(*selector)) // Lower threshold
            .collect();
        
        new_functions.sort_by(|a, b| b.1.cmp(a.1));
        
        // Add more unknown functions as templates
        for (selector, &frequency) in new_functions.iter().take(200) { // Increase new function limit
            self.function_templates.insert(selector.to_string(), FunctionTemplate {
                name: format!("unknown_func_{}", selector),
                parameter_types: self.infer_parameter_types(selector, transactions), // Smart inference
                frequency,
            });
        }
        
        self.template_count = self.function_templates.len();
        let match_percentage = (template_matches as f64 / transactions.len() as f64) * 100.0;
        println!("📊 Enhanced function analysis: {} templates, {:.1}% transactions matched", 
                 self.template_count, match_percentage);
        
        Ok(())
    }
    
    // NEW: Smart parameter type inference
    fn infer_parameter_types(&self, selector: &str, transactions: &[Transaction]) -> Vec<String> {
        let mut param_types = Vec::new();
        
        // Find transactions with this selector
        let matching_txs: Vec<Vec<u8>> = transactions.iter()
            .filter_map(|tx| {
                if let Ok(tx_bytes) = self.hex_to_bytes(&tx.input) {
                    if tx_bytes.len() >= 4 && hex::encode(&tx_bytes[0..4]) == *selector {
                        Some(tx_bytes[4..].to_vec()) // Return owned Vec<u8> instead of slice
                    } else {
                        None
                    }
                } else {
                    None
                }
            })
            .collect();
        
        if let Some(sample) = matching_txs.first() {
            let param_count = sample.len() / 32;
            for i in 0..param_count {
                let start = i * 32;
                let end = start + 32;
                
                // Analyze parameter patterns across all matching transactions
                let is_address = matching_txs.iter().all(|tx| {
                    tx.len() >= end && &tx[start..start + 12] == &[0u8; 12]
                });
                
                let is_small_uint = matching_txs.iter().all(|tx| {
                    tx.len() >= end && &tx[start..start + 28] == &[0u8; 28]
                });
                
                if is_address {
                    param_types.push("address".to_string());
                } else if is_small_uint {
                    param_types.push("uint256".to_string());
                } else {
                    param_types.push("bytes32".to_string());
                }
            }
        }
        
        if param_types.is_empty() {
            param_types.push("bytes".to_string()); // Fallback
        }
        
        param_types
    }
    
    // ENHANCED: Sequence pattern mining with better algorithms
    fn mine_sequence_patterns_enhanced(&mut self, transactions: &[Transaction]) -> Result<(), Box<dyn std::error::Error>> {
        let mut sequence_freq = HashMap::new();
        
        // Multi-size sliding windows for better pattern detection
        for window_size in [2, 3, 4] {
            for window in transactions.windows(window_size) {
                if let Ok(patterns) = self.extract_sequence_patterns(window) {
                    for (pattern1, pattern2) in patterns {
                        *sequence_freq.entry((pattern1, pattern2)).or_insert(0) += 1;
                    }
                }
            }
        }
        
        // Store patterns that appear 3+ times (lower threshold)
        for ((pattern1, pattern2), freq) in sequence_freq {
            if freq >= 3 {
                self.sequence_patterns.insert(pattern1, pattern2);
            }
        }
        
        println!("📊 Found {} enhanced sequence patterns", self.sequence_patterns.len());
        Ok(())
    }
    
    fn extract_sequence_patterns(&self, window: &[Transaction]) -> Result<Vec<(Vec<u8>, Vec<u8>)>, Box<dyn std::error::Error>> {
        let mut patterns = Vec::new();
        
        for i in 0..window.len()-1 {
            if let (Ok(tx1), Ok(tx2)) = (self.hex_to_bytes(&window[i].input), self.hex_to_bytes(&window[i+1].input)) {
                if tx1.len() >= 12 && tx2.len() >= 12 {
                    // Extract multiple pattern sizes
                    for pattern_size in [8, 16, 24] {
                        if tx1.len() >= pattern_size && tx2.len() >= pattern_size {
                            let pattern1 = tx1[0..pattern_size].to_vec();
                            let pattern2 = tx2[0..pattern_size].to_vec();
                            patterns.push((pattern1, pattern2));
                        }
                    }
                }
            }
        }
        
        Ok(patterns)
    }
    
    fn build_address_patterns(&mut self, transactions: &[Transaction]) -> Result<(), Box<dyn std::error::Error>> {
        // Build from->to address relationship patterns
        for tx in transactions {
            if let Some(ref to_addr) = tx.to {
                self.address_patterns
                    .entry(tx.from_addr.clone())
                    .or_insert_with(Vec::new)
                    .push(to_addr.clone());
            }
        }
        
        // Keep only addresses with multiple interactions
        self.address_patterns.retain(|_, interactions| interactions.len() >= 3);
        
        println!("📊 Found {} address patterns", self.address_patterns.len());
        Ok(())
    }
    
    fn finalize_analysis(&mut self) {
        println!("✅ Batch analysis complete:");
        println!("  📚 Value dictionary: {} entries", self.dict_size);
        println!("  🔧 Function templates: {} patterns", self.template_count);
        println!("  🔗 Sequence patterns: {} chains", self.sequence_patterns.len());
        println!("  📧 Address patterns: {} relationships", self.address_patterns.len());
    }
    
    fn hex_to_bytes(&self, hex: &str) -> Result<Vec<u8>, hex::FromHexError> {
        let clean_hex = if hex.starts_with("0x") { &hex[2..] } else { hex };
        hex::decode(clean_hex)
    }
    
    // Getters for main.rs
    pub fn get_dict_size(&self) -> usize {
        self.dict_size
    }
    
    pub fn get_template_count(&self) -> usize {
        self.template_count
    }
    
    pub fn get_value_dictionary(&self) -> &HashMap<Vec<u8>, u16> {
        &self.value_dictionary
    }
    
    pub fn get_function_templates(&self) -> &HashMap<String, FunctionTemplate> {
        &self.function_templates
    }
    
    pub fn get_sequence_patterns(&self) -> &HashMap<Vec<u8>, Vec<u8>> {
        &self.sequence_patterns
    }
}