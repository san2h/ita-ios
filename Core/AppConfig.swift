import CoreLocation
import Foundation

enum AppConfig {
    /// Mesmo projeto Supabase do app web/Android.
    static let supabaseURL = URL(string: "https://jjdrudvqkfqbvayhyfrh.supabase.co")!

    /// Chave anon (pública por natureza; a segurança vem das políticas RLS no Supabase).
    static let supabaseAnonKey = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImpqZHJ1ZHZxa2ZxYnZheWh5ZnJoIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODQwOTc1ODUsImV4cCI6MjA5OTY3MzU4NX0.BdlfX0agaktuPDMiiIQDSh3pdIZhjNcU1BKr4-hstyI"

    /// Bucket público onde ficam logos e fotos dos comércios.
    static let merchantsBucketURL = URL(string: "https://jjdrudvqkfqbvayhyfrh.supabase.co/storage/v1/object/public/merchants/")!

    /// Retorno do login com Google (ASWebAuthenticationSession).
    /// Precisa estar em Supabase → Authentication → URL Configuration → Redirect URLs.
    static let authCallbackURL = URL(string: "com.itacare.app://login-callback")!

    /// Página web onde o usuário redefine a senha (mesmo fluxo do app web).
    static let passwordResetURL = URL(string: "https://app.maisitacare.io/reset-password")!

    /// Site do +iTACARÉ (páginas completas de comércios e locais).
    static let webBaseURL = URL(string: "https://app.maisitacare.io")!

    /// Endereços aceitos nos QR Codes do +iTACARÉ (o antigo `itacare.app` continua nos QRs já impressos).
    static let qrHosts: Set<String> = ["app.maisitacare.io", "maisitacare.io", "www.maisitacare.io", "itacare.app", "www.itacare.app"]

    /// Contato publicado (a Apple exige para apps com conteúdo de usuários) e páginas legais.
    static let supportEmail = "1tick.appteam@gmail.com"
    static let privacyURL = webBaseURL.appendingPathComponent("privacy")
    static let termsURL = webBaseURL.appendingPathComponent("terms")
    /// Versão dos Termos gravada no aceite do cadastro (`VERSAO_TERMOS` do Register.jsx).
    static let termsVersion = "2026-12"
    static let supportURL = webBaseURL.appendingPathComponent("support")

    /// Link único de download do app, usado no QR e no compartilhamento ("Baixe o App +iTA").
    /// Página pública do app (`public/info` do repo web), que já existe e leva às lojas. O link da App Store entra lá, sem novo build.
    static let appDownloadURL = URL(string: "https://app.maisitacare.io/info/")!

    /// Fallback de GPS (mesmo valor de ITACARE_CENTRO no app web).
    static let itacareCenter = CLLocationCoordinate2D(latitude: -14.2784, longitude: -38.9957)
}
