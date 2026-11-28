# +iTACARÉ — iOS

App iOS nativo em SwiftUI do +iTACARÉ: guia turístico, mapa de comércios, Guia IA, previsão de surf e check-in gamificado em Itacaré (BA).

- **Requisitos:** iOS 17+, iPhone.
- **Projeto:** gerado pelo [XcodeGen](https://github.com/yonaskolb/XcodeGen) a partir de `project.yml`.
  Num Mac: `brew install xcodegen && xcodegen generate && open Itacare.xcodeproj`.
- **CI:** cada push em `main` compila, roda os testes e tira prints de todas as telas (claro/escuro).
  Os resultados ficam no branch [`ci-results`](../../tree/ci-results).
- **Backend:** Supabase compartilhado com as versões web e Android (`san2h/-iTACARE`).
