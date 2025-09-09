//use std::collections::HashMap;
use crate::batch_analyzer::{BatchAnalyzer, FunctionTemplate};

#[derive(Clone)]
pub struct ZeroCompressor {
    batch_analyzer: BatchAnalyzer,
}

#[derive(Debug)]
pub enum CompressionStrategy {
    Template,
    Dictionary,
    ZeroByte,
    Combined,
    Predictive,
    Original,
}

impl ZeroCompressor {
    pub fn new(analyzer: BatchAnalyzer) -> Self {
        Self {
            batch_analyzer: analyzer,
        }
    }
    
    pub fn compress_with_strategy(&mut self, data: &[u8]) -> Result<(Vec<u8>, String), Box<dyn std::error::Error>> {
        if data.len() < 4 {
            return Ok((data.to_vec(), "original".to_string()));
        }
        
        // Extract function selector
        let selector = hex::encode(&data[0..4]);
        
        // Try all compression strategies
        let mut candidates = Vec::new();
        
        // 1. Template compression for known functions
        if let Some(template) = self.batch_analyzer.get_function_templates().get(&selector) {
            if let Ok(compressed) = self.compress_with_template(data, template) {
                if compressed.len() < data.len() {
                    candidates.push((compressed, "template".to_string()));
                }
            }
        }
        
        // 2. Dictionary compression
        if let Ok(compressed) = self.compress_with_dictionary(data) {
            if compressed.len() < data.len() {
                candidates.push((compressed, "dictionary".to_string()));
            }
        }
        
        // 3. Enhanced zero-byte compression
        if let Ok(compressed) = self.compress_zero_bytes_enhanced(data) {
            if compressed.len() < data.len() {
                candidates.push((compressed, "zero_byte".to_string()));
            }
        }
        
        // 4. Combined template + dictionary
        if let Some(template) = self.batch_analyzer.get_function_templates().get(&selector) {
            if let Ok(compressed) = self.compress_combined(data, template) {
                if compressed.len() < data.len() {
                    candidates.push((compressed, "combined".to_string()));
                }
            }
        }
        
        // 5. Predictive compression using sequence patterns
        if let Ok(compressed) = self.compress_predictive(data) {
            if compressed.len() < data.len() {
                candidates.push((compressed, "predictive".to_string()));
            }
        }
        
        // Choose best compression
        if let Some((best_compressed, strategy)) = candidates.iter().min_by_key(|(compressed, _)| compressed.len()) {
            Ok((best_compressed.clone(), strategy.clone()))
        } else {
            Ok((data.to_vec(), "original".to_string()))
        }
    }
    
    fn compress_with_template(&self, data: &[u8], template: &FunctionTemplate) -> Result<Vec<u8>, Box<dyn std::error::Error>> {
        let mut compressed = Vec::new();
        
        // Add compression type marker
        compressed.push(0x01);
        
        // Add function selector (4 bytes)
        compressed.extend_from_slice(&data[0..4]);
        
        let mut offset = 4;
        
        // Compress parameters based on template
        for param_type in &template.parameter_types {
            if offset >= data.len() {
                break;
            }
            
            match param_type.as_str() {
                "address" => {
                    if offset + 32 <= data.len() {
                        let word = &data[offset..offset + 32];
                        // Check if it's a padded address (first 12 bytes are zero)
                        if word[0..12] == [0u8; 12] {
                            compressed.push(0x01); // Padded address marker
                            compressed.extend_from_slice(&word[12..32]); // 20 bytes
                        } else {
                            compressed.push(0x00); // Full word marker
                            compressed.extend_from_slice(word); // 32 bytes
                        }
                        offset += 32;
                    }
                }
                "uint256" => {
                    if offset + 32 <= data.len() {
                        let value = &data[offset..offset + 32];
                        // Remove leading zeros
                        let trimmed = trim_leading_zeros(value);
                        if trimmed.len() < 32 {
                            compressed.push(trimmed.len() as u8);
                            compressed.extend_from_slice(trimmed);
                        } else {
                            compressed.push(32);
                            compressed.extend_from_slice(value);
                        }
                        offset += 32;
                    }
                }
                "uint24" => {
                    if offset + 32 <= data.len() {
                        // Extract 3 bytes from the end of the 32-byte word
                        compressed.extend_from_slice(&data[offset + 29..offset + 32]);
                        offset += 32;
                    }
                }
                "bytes" | "bytes[]" | "address[]" => {
                    // Dynamic data - copy remaining bytes
                    compressed.extend_from_slice(&data[offset..]);
                    break;
                }
                _ => {
                    // Unknown type, copy as 32-byte word
                    if offset + 32 <= data.len() {
                        compressed.extend_from_slice(&data[offset..offset + 32]);
                        offset += 32;
                    }
                }
            }
        }
        
        Ok(compressed)
    }
    
    fn compress_with_dictionary(&self, data: &[u8]) -> Result<Vec<u8>, Box<dyn std::error::Error>> {
        let mut compressed = Vec::new();
        compressed.push(0x02); // Dictionary compression marker
        
        let dictionary = self.batch_analyzer.get_value_dictionary();
        let mut i = 0;
        
        while i < data.len() {
            let mut found_match = false;
            
            // ENHANCED: Try multiple chunk sizes for better compression with your larger dictionary
            let chunk_sizes = [32, 20, 16, 8, 4]; // Prioritize larger chunks
            
            for &size in &chunk_sizes {
                if !found_match && i + size <= data.len() {
                    let chunk = &data[i..i + size];
                    if let Some(&dict_index) = dictionary.get(chunk) {
                        // Use different markers for different sizes
                        match size {
                            32 => compressed.push(0xFD), // 32-byte chunk
                            20 => compressed.push(0xFC), // Address chunk  
                            16 => compressed.push(0xFB), // 16-byte chunk
                            8 => compressed.push(0xFA),  // 8-byte chunk
                            4 => compressed.push(0xF9),  // 4-byte chunk
                            _ => compressed.push(0xF8),  // Other sizes
                        }
                        compressed.extend_from_slice(&dict_index.to_be_bytes());
                        i += size;
                        found_match = true;
                        break;
                    }
                }
            }
            
            // No dictionary match, copy byte
            if !found_match {
                compressed.push(data[i]);
                i += 1;
            }
        }
        
        Ok(compressed)
    }
    
    fn compress_zero_bytes_enhanced(&self, data: &[u8]) -> Result<Vec<u8>, Box<dyn std::error::Error>> {
        let mut compressed = Vec::new();
        compressed.push(0x03); // Zero-byte compression marker
        
        let mut i = 0;
        
        while i < data.len() {
            // Count consecutive zeros
            let mut zero_count = 0;
            let mut j = i;
            while j < data.len() && data[j] == 0 {
                zero_count += 1;
                j += 1;
            }
            
            if zero_count >= 2 { // Compress sequences of 2+ zeros
                if zero_count < 128 {
                    compressed.push(0x00); // Zero marker
                    compressed.push(zero_count as u8);
                } else {
                    compressed.push(0x00); // Zero marker
                    compressed.push(0xFF); // Extended length marker
                    compressed.extend_from_slice(&(zero_count as u16).to_be_bytes());
                }
                i = j;
            } else {
                // Count non-zero bytes
                let mut non_zero_count = 0;
                let mut k = i;
                while k < data.len() && (data[k] != 0 || (k + 1 < data.len() && data[k + 1] != 0)) {
                    non_zero_count += 1;
                    k += 1;
                }
                
                // Encode non-zero sequence
                if non_zero_count > 0 {
                    if non_zero_count < 128 {
                        compressed.push(non_zero_count as u8 | 0x80); // Non-zero marker
                    } else {
                        compressed.push(0xFF); // Extended non-zero marker
                        compressed.extend_from_slice(&(non_zero_count as u16).to_be_bytes());
                    }
                    compressed.extend_from_slice(&data[i..i + non_zero_count]);
                    i += non_zero_count;
                } else {
                    // Single byte
                    compressed.push(0x81); // Single byte marker
                    compressed.push(data[i]);
                    i += 1;
                }
            }
        }
        
        Ok(compressed)
    }
    
    fn compress_combined(&self, data: &[u8], template: &FunctionTemplate) -> Result<Vec<u8>, Box<dyn std::error::Error>> {
        // First apply template compression
        let template_compressed = self.compress_with_template(data, template)?;
        
        // Then apply dictionary compression on the result
        let mut final_compressed = Vec::new();
        final_compressed.push(0x04); // Combined compression marker
        
        let dictionary = self.batch_analyzer.get_value_dictionary();
        let mut i = 1; // Skip the template marker
        
        while i < template_compressed.len() {
            // Try dictionary compression on template result
            if i + 32 <= template_compressed.len() {
                let chunk = &template_compressed[i..i + 32];
                if let Some(&dict_index) = dictionary.get(chunk) {
                    final_compressed.push(0xFD);
                    final_compressed.extend_from_slice(&dict_index.to_be_bytes());
                    i += 32;
                    continue;
                }
            }
            
            final_compressed.push(template_compressed[i]);
            i += 1;
        }
        
        Ok(final_compressed)
    }
    
    fn compress_predictive(&self, data: &[u8]) -> Result<Vec<u8>, Box<dyn std::error::Error>> {
        let mut compressed = Vec::new();
        compressed.push(0x05); // Predictive compression marker
        
        let sequence_patterns = self.batch_analyzer.get_sequence_patterns();
        
        if data.len() >= 8 {
            let pattern = &data[0..8];
            
            // Check if we can predict based on sequence patterns
            if let Some(predicted_next) = sequence_patterns.get(pattern) {
                if data.len() >= 8 + predicted_next.len() && &data[8..8 + predicted_next.len()] == predicted_next {
                    // Successful prediction
                    compressed.push(0xFF); // Prediction success marker
                    compressed.extend_from_slice(pattern); // 8 bytes
                    compressed.extend_from_slice(&data[8 + predicted_next.len()..]); // Remainder
                    return Ok(compressed);
                }
            }
        }
        
        // No prediction possible, fall back to dictionary compression
        compressed.extend_from_slice(&self.compress_with_dictionary(data)?[1..]); // Skip dictionary marker
        
        Ok(compressed)
    }
}

fn trim_leading_zeros(data: &[u8]) -> &[u8] {
    let mut start = 0;
    while start < data.len() && data[start] == 0 {
        start += 1;
    }
    if start == data.len() {
        &data[data.len() - 1..] // Keep at least one byte
    } else {
        &data[start..]
    }
}