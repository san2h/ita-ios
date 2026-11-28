import CoreLocation
import Foundation

enum AppConfig {
    /// Mesmo projeto Supabase do app web/Android.
    static let supabaseURL = URL(string: "https://jjdrudvqkfqbvayhyfrh.supabase.co")!

    /// Chave anon (pública por natureza; a segurança vem das políticas RLS no Supabase).
    static let supabaseAnonKey = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImpqZHJ1ZHZxa2ZxYnZheWh5ZnJoIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODQwOTc1ODUsImV4cCI6MjA5OTY3MzU4NX0.BdlfX0agaktuPDMiiIQDSh3pdIZhjNcU1BKr4-hstyI"

    /// Bucket público onde ficam logos e fotos dos comércios.
    static let merchantsBucketURL = URL(string: "https://jjdrudvqkfqbvayhyfrh.supabase.co/storage/v1/object/public/merchants/")!

    /// Fallback de GPS (mesmo valor de ITACARE_CENTRO no app web).
    static let itacareCenter = CLLocationCoordinate2D(latitude: -14.2784, longitude: -38.9957)
}
