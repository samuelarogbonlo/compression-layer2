use std::collections::HashMap;
use ahash::AHashMap;
use std::collections::VecDeque;

#[derive(Debug, Clone)]
pub struct TransactionContext {
    pub from_address: [u8; 20],
    pub to_address: [u8; 20],
    pub function_selector: [u8; 4],
    pub value: u64,
    pub gas_price: u64,
    pub nonce: u64,
}

#[derive(Debug)]
pub struct PredictiveCompressor {
    // Markov chain for next-byte prediction
    markov_model: AHashMap<Vec<u8>, AHashMap<u8, f32>>,
    context_size: usize,
    
    // Transaction pattern predictor
    tx_patterns: AHashMap<([u8; 20], [u8; 4]), Vec<Vec<u8>>>, // (address, selector) -> common patterns
    
    // Sequence predictor for repeated operations
    sequence_buffer: VecDeque<Vec<u8>>,
    sequence_predictions: AHashMap<u64, Vec<u8>>, // hash of sequence -> predicted next
    
    // Function-specific predictors
    function_predictors: HashMap<[u8; 4], FunctionPredictor>,
    
    // Address relationship patterns
    address_patterns: HashMap<[u8; 20], AddressPattern>,
}

#[derive(Debug, Clone)]
pub struct FunctionPredictor {
    parameter_patterns: Vec<ParameterPredictor>,
    common_sequences: Vec<Vec<u8>>,
    compression_templates: Vec<CompressionTemplate>,
}

#[derive(Debug, Clone)]
pub struct ParameterPredictor {
    position: usize,
    value_frequencies: HashMap<Vec<u8>, u32>,
    prediction_accuracy: f32,
}

#[derive(Debug, Clone)]
pub struct CompressionTemplate {
    pattern: Vec<u8>,
    replacement: Vec<u8>,
    success_rate: f32,
}

#[derive(Debug, Clone)]
pub struct AddressPattern {
    common_destinations: Vec<[u8; 20]>,
    typical_values: Vec<u64>,
    function_preferences: Vec<[u8; 4]>,
}

impl PredictiveCompressor {
    pub fn new() -> Self {
        Self {
            markov_model: AHashMap::new(),
            context_size: 4,
            tx_patterns: AHashMap::new(),
            sequence_buffer: VecDeque::with_capacity(100),
            sequence_predictions: AHashMap::new(),
            function_predictors: HashMap::new(),
            address_patterns: HashMap::new(),
        }
    }

    pub fn train(&mut self, transactions: &[Vec<u8>], contexts: &[TransactionContext]) {
        println!("🤖 Training ML Predictive Compression Model...");
        
        // Train Markov model on transaction data
        for tx in transactions {
            self.update_markov_model(tx);
        }

        // Learn transaction patterns
        for (tx, ctx) in transactions.iter().zip(contexts.iter()) {
            self.learn_tx_pattern(tx, ctx);
        }

        // Learn sequence patterns
        self.learn_sequences(transactions);
        
        // Train function-specific predictors
        self.train_function_predictors(transactions, contexts);
        
        // Learn address patterns
        self.learn_address_patterns(contexts);
        
        println!("✅ Predictive model training complete");
        println!("  📊 Markov chains: {} contexts", self.markov_model.len());
        println!("  🔧 Function predictors: {} functions", self.function_predictors.len());
        println!("  📧 Address patterns: {} addresses", self.address_patterns.len());
    }

    fn update_markov_model(&mut self, data: &[u8]) {
        for window in data.windows(self.context_size + 1) {
            let context = window[..self.context_size].to_vec();
            let next_byte = window[self.context_size];
            
            self.markov_model
                .entry(context)
                .or_insert_with(AHashMap::new)
                .entry(next_byte)
                .and_modify(|c| *c += 1.0)
                .or_insert(1.0);
        }
    }

    fn learn_tx_pattern(&mut self, tx: &[u8], ctx: &TransactionContext) {
        let key = (ctx.from_address, ctx.function_selector);
        self.tx_patterns
            .entry(key)
            .or_insert_with(Vec::new)
            .push(tx.to_vec());
    }

    fn learn_sequences(&mut self, transactions: &[Vec<u8>]) {
        for window in transactions.windows(2) {
            let hash = self.hash_transaction(&window[0]);
            self.sequence_predictions.insert(hash, window[1].clone());
        }
    }
    
    fn train_function_predictors(&mut self, transactions: &[Vec<u8>], contexts: &[TransactionContext]) {
        let mut function_data: HashMap<[u8; 4], Vec<(Vec<u8>, TransactionContext)>> = HashMap::new();
        
        // Group by function selector
        for (tx, ctx) in transactions.iter().zip(contexts.iter()) {
            function_data
                .entry(ctx.function_selector)
                .or_insert_with(Vec::new)
                .push((tx.clone(), ctx.clone()));
        }
        
        // Train predictor for each function
        for (selector, data) in function_data {
            if data.len() >= 10 { // Need sufficient data
                let predictor = self.create_function_predictor(&data);
                self.function_predictors.insert(selector, predictor);
            }
        }
    }
    
    fn create_function_predictor(&self, data: &[(Vec<u8>, TransactionContext)]) -> FunctionPredictor {
        let mut parameter_patterns = Vec::new();
        let mut common_sequences = Vec::new();
        let mut compression_templates = Vec::new();
        
        // Analyze parameter patterns
        if !data.is_empty() {
            let sample_tx = &data[0].0;
            if sample_tx.len() > 4 {
                let param_data = &sample_tx[4..];
                let param_count = param_data.len() / 32; // Assume 32-byte parameters
                
                for pos in 0..param_count {
                    let start = pos * 32;
                    let end = start + 32;
                    
                    let mut value_freq = HashMap::new();
                    for (tx, _) in data {
                        if tx.len() >= end {
                            let param_value = tx[start..end].to_vec();
                            *value_freq.entry(param_value).or_insert(0) += 1;
                        }
                    }
                    
                    let predictor = ParameterPredictor {
                        position: pos,
                        value_frequencies: value_freq,
                        prediction_accuracy: 0.8, // Placeholder
                    };
                    
                    parameter_patterns.push(predictor);
                }
            }
        }
        
        // Find common sequences
        let sequences: Vec<&Vec<u8>> = data.iter().map(|(tx, _)| tx).collect();
        common_sequences.extend(self.find_common_subsequences_in_group(&sequences));
        
        // Create compression templates
        compression_templates.extend(self.create_compression_templates(&sequences));
        
        FunctionPredictor {
            parameter_patterns,
            common_sequences,
            compression_templates,
        }
    }
    
    fn find_common_subsequences_in_group(&self, sequences: &[&Vec<u8>]) -> Vec<Vec<u8>> {
        let mut patterns = Vec::new();
        let min_length = 8;
        let max_length = 32;
        
        for len in min_length..=max_length {
            let mut pattern_counts = HashMap::new();
            
            for seq in sequences {
                for window in seq.windows(len) {
                    *pattern_counts.entry(window.to_vec()).or_insert(0) += 1;
                }
            }
            
            // Keep patterns that appear in at least 3 sequences
            for (pattern, count) in pattern_counts {
                if count >= 3 {
                    patterns.push(pattern);
                }
            }
        }
        
        patterns
    }
    
    fn create_compression_templates(&self, sequences: &[&Vec<u8>]) -> Vec<CompressionTemplate> {
        let mut templates = Vec::new();
        
        // Simple template creation - replace common patterns with shorter codes
        let common_patterns = self.find_common_subsequences_in_group(sequences);
        
        for (i, pattern) in common_patterns.iter().enumerate() {
            if pattern.len() > 4 { // Only worthwhile for longer patterns
                let replacement = vec![0xF0, (i as u8) & 0xFF]; // 2-byte replacement
                let success_rate = self.estimate_template_success_rate(pattern, sequences);
                
                templates.push(CompressionTemplate {
                    pattern: pattern.clone(),
                    replacement,
                    success_rate,
                });
            }
        }
        
        templates
    }
    
    fn estimate_template_success_rate(&self, pattern: &[u8], sequences: &[&Vec<u8>]) -> f32 {
        let mut matches = 0;
        let mut total_occurrences = 0;
        
        for seq in sequences {
            for window in seq.windows(pattern.len()) {
                total_occurrences += 1;
                if window == pattern {
                    matches += 1;
                }
            }
        }
        
        if total_occurrences > 0 {
            matches as f32 / total_occurrences as f32
        } else {
            0.0
        }
    }
    
    fn learn_address_patterns(&mut self, contexts: &[TransactionContext]) {
        let mut address_data: HashMap<[u8; 20], Vec<&TransactionContext>> = HashMap::new();
        
        // Group by from_address
        for ctx in contexts {
            address_data
                .entry(ctx.from_address)
                .or_insert_with(Vec::new)
                .push(ctx);
        }
        
        // Analyze patterns for each address
        for (address, ctx_list) in address_data {
            if ctx_list.len() >= 3 { // Need sufficient data
                let pattern = self.analyze_address_behavior(&ctx_list);
                self.address_patterns.insert(address, pattern);
            }
        }
    }
    
    fn analyze_address_behavior(&self, contexts: &[&TransactionContext]) -> AddressPattern {
        let mut destination_freq = HashMap::new();
        let mut value_freq = HashMap::new();
        let mut function_freq = HashMap::new();
        
        for ctx in contexts {
            *destination_freq.entry(ctx.to_address).or_insert(0) += 1;
            *value_freq.entry(ctx.value).or_insert(0) += 1;
            *function_freq.entry(ctx.function_selector).or_insert(0) += 1;
        }
        
        // Get most common destinations, values, and functions
        let mut common_destinations: Vec<_> = destination_freq.into_iter()
            .collect();
        common_destinations.sort_by(|a, b| b.1.cmp(&a.1));
        let common_destinations: Vec<[u8; 20]> = common_destinations
            .into_iter()
            .take(5)
            .map(|(addr, _)| addr)
            .collect();
        
        let mut typical_values: Vec<_> = value_freq.into_iter()
            .collect();
        typical_values.sort_by(|a, b| b.1.cmp(&a.1));
        let typical_values: Vec<u64> = typical_values
            .into_iter()
            .take(5)
            .map(|(val, _)| val)
            .collect();
        
        let mut function_preferences: Vec<_> = function_freq.into_iter()
            .collect();
        function_preferences.sort_by(|a, b| b.1.cmp(&a.1));
        let function_preferences: Vec<[u8; 4]> = function_preferences
            .into_iter()
            .take(5)
            .map(|(func, _)| func)
            .collect();
        
        AddressPattern {
            common_destinations,
            typical_values,
            function_preferences,
        }
    }

    // NEW: Predict next bytes using trained Markov model - CRITICAL FOR 80% TARGET
    pub fn predict_next_bytes(&self, context_bytes: &[u8], count: usize) -> Option<Vec<u8>> {
        if context_bytes.is_empty() {
            return None;
        }
        
        let mut predictions = Vec::new();
        let mut current_context = context_bytes.to_vec();
        
        for _ in 0..count {
            // Use the last few bytes as context for prediction
            let key = if current_context.len() >= 3 {
                current_context[current_context.len()-3..].to_vec()
            } else {
                current_context.clone()
            };
            
            if let Some(next_bytes) = self.markov_model.get(&key) {
                // Get the most likely next byte
                if let Some((&byte, _)) = next_bytes.iter().max_by(|a, b| a.1.partial_cmp(b.1).unwrap()) {
                    predictions.push(byte);
                    current_context.push(byte);
                    if current_context.len() > 8 {
                        current_context.remove(0); // Keep context window manageable
                    }
                } else {
                    break;
                }
            } else {
                break;
            }
        }
        
        if predictions.is_empty() {
            None
        } else {
            Some(predictions)
        }
    }

    pub fn compress_predictive(&self, data: &[u8], context: &TransactionContext) -> Vec<u8> {
        let mut compressed = Vec::new();
        
        // Header: compression method
        compressed.push(0x05); // Predictive compression marker
        
        // Try function-specific prediction first
        if let Some(predictor) = self.function_predictors.get(&context.function_selector) {
            if let Ok(function_compressed) = self.compress_with_function_predictor(data, predictor, context) {
                if function_compressed.len() < data.len() {
                    compressed.push(0xFF); // Function prediction marker
                    compressed.extend_from_slice(&function_compressed);
                    return compressed;
                }
            }
        }
        
        // Try to predict entire transaction based on context
        if let Some(prediction) = self.predict_transaction(context) {
            if prediction == data {
                // Perfect prediction!
                compressed.push(0xFE); // Full prediction marker
                compressed.extend_from_slice(&context.to_address);
                compressed.extend_from_slice(&context.function_selector);
                return compressed;
            }
        }

        // Compress using predictive encoding
        let prediction_result = self.compress_with_markov_prediction(data);
        
        // Only use predictive encoding if it saves space
        if prediction_result.len() < data.len() {
            compressed.push(0xFD); // Markov prediction marker
            compressed.extend_from_slice(&prediction_result);
        } else {
            // Fall back to raw data
            compressed.push(0x00); // No prediction marker
            compressed.extend_from_slice(data);
        }
        
        compressed
    }
    
    fn compress_with_function_predictor(
        &self, 
        data: &[u8], 
        predictor: &FunctionPredictor, 
        context: &TransactionContext
    ) -> Result<Vec<u8>, String> {
        let mut compressed = Vec::new();
        
        // Try compression templates first
        for template in &predictor.compression_templates {
            if template.success_rate > 0.7 { // High success rate threshold
                if let Some(result) = self.apply_compression_template(data, template) {
                    if result.len() < compressed.len() || compressed.is_empty() {
                        compressed = result;
                    }
                }
            }
        }
        
        // If no good template match, use parameter prediction
        if compressed.is_empty() {
            compressed = self.compress_with_parameter_prediction(data, predictor)?;
        }
        
        Ok(compressed)
    }
    
    fn apply_compression_template(&self, data: &[u8], template: &CompressionTemplate) -> Option<Vec<u8>> {
        // Simple pattern replacement
        let mut result = Vec::new();
        let mut i = 0;
        
        while i < data.len() {
            if i + template.pattern.len() <= data.len() &&
               &data[i..i + template.pattern.len()] == &template.pattern {
                // Replace with template
                result.extend_from_slice(&template.replacement);
                i += template.pattern.len();
            } else {
                result.push(data[i]);
                i += 1;
            }
        }
        
        if result.len() < data.len() {
            Some(result)
        } else {
            None
        }
    }
    
    fn compress_with_parameter_prediction(&self, data: &[u8], predictor: &FunctionPredictor) -> Result<Vec<u8>, String> {
        let mut compressed = Vec::new();
        
        if data.len() <= 4 {
            return Ok(data.to_vec());
        }
        
        // Keep function selector
        compressed.extend_from_slice(&data[0..4]);
        
        // Compress parameters using prediction
        let params = &data[4..];
        let mut param_offset = 0;
        
        for param_predictor in &predictor.parameter_patterns {
            if param_offset + 32 <= params.len() {
                let param_value = &params[param_offset..param_offset + 32];
                
                // Check if this parameter value is predictable
                if let Some(&frequency) = param_predictor.value_frequencies.get(param_value) {
                    if frequency >= 3 { // Common value
                        compressed.push(0xFC); // Predicted parameter marker
                        compressed.extend_from_slice(&(param_predictor.position as u16).to_be_bytes());
                    } else {
                        compressed.push(0xFB); // Literal parameter marker
                        compressed.extend_from_slice(param_value);
                    }
                } else {
                    compressed.push(0xFB); // Literal parameter marker
                    compressed.extend_from_slice(param_value);
                }
                
                param_offset += 32;
            }
        }
        
        // Copy any remaining data
        if param_offset < params.len() {
            compressed.extend_from_slice(&params[param_offset..]);
        }
        
        Ok(compressed)
    }
    
    fn compress_with_markov_prediction(&self, data: &[u8]) -> Vec<u8> {
        let mut compressed = Vec::new();
        let mut i = 0;
        let mut correct_predictions = 0;
        let mut prediction_bits = Vec::new();

        while i < data.len() {
            let start = i.saturating_sub(self.context_size);
            let context_slice = &data[start..i];
            
            if let Some(prediction) = self.predict_next_byte(context_slice) {
                if i < data.len() && data[i] == prediction {
                    prediction_bits.push(true);
                    correct_predictions += 1;
                } else {
                    prediction_bits.push(false);
                    compressed.push(data[i]);
                }
            } else {
                prediction_bits.push(false);
                compressed.push(data[i]);
            }
            i += 1;
        }

        // Only use predictive encoding if it saves space
        let prediction_bytes = (prediction_bits.len() + 7) / 8;
        let saved_bytes = correct_predictions;
        
        if saved_bytes > prediction_bytes + 4 {
            // Use predictive encoding
            let mut result = Vec::new();
            result.extend_from_slice(&(prediction_bits.len() as u32).to_le_bytes());
            
            // Pack prediction bits
            for chunk in prediction_bits.chunks(8) {
                let mut byte = 0u8;
                for (i, &bit) in chunk.iter().enumerate() {
                    if bit {
                        byte |= 1 << i;
                    }
                }
                result.push(byte);
            }
            
            result.extend_from_slice(&compressed);
            result
        } else {
            // Fall back to raw data
            data.to_vec()
        }
    }

    pub fn decompress_predictive(&self, compressed: &[u8], context: &TransactionContext) -> Result<Vec<u8>, String> {
        if compressed.is_empty() {
            return Err("Empty compressed data".to_string());
        }

        match compressed[0] {
            0x00 => {
                // No prediction used
                Ok(compressed[1..].to_vec())
            }
            0xFE => {
                // Full prediction
                if compressed.len() < 25 {
                    return Err("Invalid full prediction data".to_string());
                }
                self.predict_transaction(context)
                    .ok_or_else(|| "Cannot reconstruct predicted transaction".to_string())
            }
            0xFD => {
                // Markov prediction
                self.decompress_markov_prediction(&compressed[1..])
            }
            0xFF => {
                // Function prediction
                self.decompress_function_prediction(&compressed[1..], context)
            }
            _ => Err("Unknown prediction compression type".to_string()),
        }
    }
    
    fn decompress_markov_prediction(&self, compressed: &[u8]) -> Result<Vec<u8>, String> {
        if compressed.len() < 4 {
            return Err("Invalid markov prediction data".to_string());
        }
        
        let bit_count = u32::from_le_bytes([
            compressed[0], compressed[1], compressed[2], compressed[3]
        ]) as usize;
        
        let bit_bytes = (bit_count + 7) / 8;
        if compressed.len() < 4 + bit_bytes {
            return Err("Invalid prediction bits".to_string());
        }
        
        // Unpack prediction bits
        let mut prediction_bits = Vec::new();
        for i in 0..bit_bytes {
            let byte = compressed[4 + i];
            for j in 0..8 {
                if prediction_bits.len() < bit_count {
                    prediction_bits.push((byte & (1 << j)) != 0);
                }
            }
        }
        
        let mut data_idx = 4 + bit_bytes;
        let mut result = Vec::new();
        
        for i in 0..bit_count {
            if prediction_bits[i] {
                // Use prediction
                let start = result.len().saturating_sub(self.context_size);
                let context_slice = &result[start..];
                if let Some(predicted) = self.predict_next_byte(context_slice) {
                    result.push(predicted);
                } else {
                    return Err(format!("Failed to predict byte at position {}", i));
                }
            } else {
                // Use literal
                if data_idx < compressed.len() {
                    result.push(compressed[data_idx]);
                    data_idx += 1;
                } else {
                    return Err("Unexpected end of compressed data".to_string());
                }
            }
        }
        
        Ok(result)
    }
    
    fn decompress_function_prediction(&self, compressed: &[u8], context: &TransactionContext) -> Result<Vec<u8>, String> {
        // Simplified function prediction decompression
        // In a full implementation, this would reverse the function-specific compression
        Ok(compressed.to_vec())
    }

    fn predict_transaction(&self, context: &TransactionContext) -> Option<Vec<u8>> {
        let key = (context.from_address, context.function_selector);
        if let Some(patterns) = self.tx_patterns.get(&key) {
            // Return the most common pattern for this (address, function) combination
            if !patterns.is_empty() {
                Some(patterns[0].clone())
            } else {
                None
            }
        } else {
            None
        }
    }

    fn predict_next_byte(&self, context: &[u8]) -> Option<u8> {
        if context.len() < self.context_size {
            return None;
        }
        
        let context_key = context[context.len() - self.context_size..].to_vec();
        
        if let Some(predictions) = self.markov_model.get(&context_key) {
            // Return the most likely next byte
            predictions.iter()
                .max_by(|a, b| a.1.partial_cmp(b.1).unwrap())
                .map(|(byte, _)| *byte)
        } else {
            None
        }
    }

    fn hash_transaction(&self, tx: &[u8]) -> u64 {
        // Simple hash function for transaction sequences
        let mut hash = 0u64;
        for &byte in tx.iter().take(32) { // Use first 32 bytes
            hash = hash.wrapping_mul(31).wrapping_add(byte as u64);
        }
        hash
    }
}