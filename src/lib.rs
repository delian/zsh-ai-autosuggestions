pub mod api;
pub mod cache;
pub mod config;
pub mod ipc;
pub mod privacy;
pub mod providers;
pub mod types;

pub use types::*;

#[cfg(test)]
mod tests {
    #[test]
    fn test_module_exports() {
        // Basic test to ensure all modules are properly exported
        // This will catch compilation issues in the module structure
        assert!(true);
    }
}