# +iTACARÉ iOS — contexto para o agente

App iOS nativo (SwiftUI, iOS 17+) do +iTACARÉ. Web/PWA e Android (Capacitor) vivem em `san2h/-iTACARE`
e continuam existindo em paralelo; este repo é só o iOS. Backend compartilhado: Supabase `jjdrudvqkfqbvayhyfrh`.

## Como compila
- Não há Mac local. O `.xcodeproj` é gerado pelo **XcodeGen** a partir de `project.yml` (não commitar o .xcodeproj).
- Todo push em `main` roda `.github/workflows/ios.yml` num runner macOS: build → testes → prints das telas.
- O resultado vai para o branch órfão **`ci-results`** (`status.txt`, `build-issues.txt`, `test-summary.txt`, `screenshots/`).
  Para diagnosticar: `git fetch origin +ci-results:refs/remotes/origin/ci-results && git show origin/ci-results:status.txt`
  (o `+` é obrigatório: o branch é reescrito a cada run). Confira se o `commit:` bate com o seu push.
- Telas isoladas (login, cadastro, onboarding, perfil, mapa…): launch argument `-screenshotScreen <nome>`
  (ver `DebugLaunch.Screen`); as de mapa usam `SampleMerchants` (dados fictícios, só DEBUG).
- Telas do Guia IA nos prints: `guideConsent`, `guideChat`, `guideChatLoading` (conversa fictícia em `Core/Guide/SampleGuide.swift`, só DEBUG).
- Telas da Home nos prints: `homeSample`, `homeSampleBottom` (rolada até o fim) e `homeEmpty` (dados fictícios em `Core/Home/SampleHome.swift`, só DEBUG).
- Home: maré calculada localmente (`Core/Tides`; tábua estática só 25/07–21/08/2026, fora disso é estimativa harmônica — mostrar como estimativa). Atalhos só dos recursos nativos; pagamento em Itacoins NÃO portado (`PromoRedeeming` é só o gancho); contagem de cliques precisa de RPC no servidor (`PromoClickTracking`).
- Telas do Painel nos prints: `profileDashboard` e `profileDashboardBottom` (dados fictícios em `Core/Profile/SampleProfile.swift`, só DEBUG).
- Painel (aba Perfil, `Features/Profile`): identidade + QR "Meu ID" (`https://itacare.app/invite/<uuid>`, lido pelo scanner VisionKit e enviado à RPC `accept_qr_networking`), Itacoins (só saldo e extrato; doação/pagamento NÃO portados), XP/níveis (`XPLevel`, cópia de `LEVEL_THRESHOLDS`), convite e card "Baixe o App" (QR de `AppConfig.appDownloadURL`). Admin, Teia Geométrica e link do APK ficam de fora.
- `AppConfig.appDownloadURL` (`https://itacare.app/baixar`) é uma página que o SITE precisa servir redirecionando por aparelho (iPhone → App Store/TestFlight, Android → APK). Trocar o destino lá, sem novo build.
- Atalhos da Home (`QuickAction.all`): todas as seções. `isAvailable == false` mostra "Em breve"; ao criar a tela, passar a abrir (ver `QuickAction.init`).
- Cuidado: nunca ler a mesma propriedade `@Observable` no lado direito de `prop?.campo = ...` (violação de exclusividade, derruba o app); calcule o valor antes.
- Telas do +iTA nos prints: `premiumSurf`, `premiumSurfBottom` e `premiumLocked` (conta gratuita). Dados fictícios em `Core/Surf/SampleSurf.swift` (25/07/2026, dia com tábua de maré).
- +iTA (`Features/Premium`): `PremiumSection` (ids = abas do web = `premiumTab` dos atalhos). Todas as seções têm tela (`isAvailable`); ao criar outra, ligar no `switch` do `PremiumView.content`. Exige login + plano Premium; a assinatura (StoreKit 2) entra no lugar do aviso de `locked`.
- Surf: previsão baixada uma vez por pico (Open-Meteo marine+forecast, fuso America/Bahia); dado ausente = "—", nunca valor inventado. Reportes com foto NÃO portados (no web são simulados) — card "Em breve".
- Clubes (`Features/Clubs`, sub-aba do +iTA, `PremiumSection.clubs`): lista + detalhe (Info/Chat/Membros/Galeria; não-membro só vê Info). Dois tipos: aberto e pago. Pago fica BLOQUEADO ("chegam em breve") até existir pagamento real (`ClubPaying`; o web simulava). `member_limit` é aplicado no app. XP de entrar via RPC `award_xp("JOIN_CLUB")` (`XPAwarding`, nunca lança). Chat atualiza a cada 5 s com a aba aberta (sem Realtime).
- Moderação (App Store 1.2): denunciar mensagem/foto/usuário e bloquear (`ModerationRepository`, tabelas `content_reports` e `user_blocks`). O SQL está em `Backend/clubs_moderation.sql` e PRECISA ser rodado no Supabase pelo dono. Conteúdo de bloqueados é filtrado no `ClubDetailViewModel`. Falta tela para desbloquear. Corrida (GPS/histórico/ranking) adiada.
- Prints dos Clubes: `premiumClubs`, `clubInfoPaid`, `clubChat` (dados em `Core/Clubs/SampleClubs.swift`, só DEBUG). Arquivos saem como `screenshots/screen-<nome>.png`.
- Cuidado: não usar `unowned` entre view models (o pai pode ser liberado nos testes); referência forte quando não há ciclo.
- Seções comunitárias do +iTA (`Features/Community`, `Core/Community`, `Models/Community`; hub em `AppEnvironment.community`): Serviços, Caronas, Mercado, BnB e Salve!/SOS. Só a Corrida falta (Delivery e Caronas ao vivo prontos). Todos os conteúdos de usuário têm denunciar/bloquear (`CommunityModeration`, tipos novos em `ReportTarget` e no SQL `Backend/clubs_moderation.sql` — RODAR DE NOVO no Supabase). Chat por anúncio genérico (`ThreadChatView`, `ListingKind` = tabela/coluna): só `service_messages` tem imagem; cada um vê só mensagens em que é remetente/destinatário; recarrega a cada 5 s.
- Decisões das seções: Caronas: lista sem localização de usuários (o mapa ao vivo é opt-in, ver abaixo) e sem XP por "encerrar" (farmável); caronas passadas somem; Mercado publica direto como no web (`status approved`), então depende de denúncia; Serviços sem `pending_photo_xp`; BnB sem reserva/pagamento (combina no chat). Salve!: só mostra alertas meus ou em que fui avisado, de até 48 h; SOS crítico = segurar 6 s (com ação de acessibilidade) e envia SEM localização se o GPS não estiver disponível (nunca o centro da cidade); push ainda não existe, a tela diz isso e oferece ligar 190/192/193. Alterar a rede S.O.S atualiza as duas direções de `friends`.
- Nomes: não usar `Product` (conflita com StoreKit; o modelo é `MarketProduct`) nem `SectionHeader` (é da Home; o da comunidade é `SectionTitleBar`).
- Prints: `premiumServices`, `premiumRides`, `premiumMarket`, `premiumRentals`, `premiumSalve`, `threadChat` (dados em `Core/Community/SampleCommunity.swift`, só DEBUG; `SessionStore.preview(userID:)` só nessas telas).
- Prints por aba: o app aceita o launch argument `-screenshotTab <home|map|guide|premium|profile>` (só em DEBUG).

## Arquitetura
- MVVM com `@Observable`. Serviços atrás de protocolos, injetados por `AppEnvironment` (`.environment()`).
- Pastas: `App/` (entrada, abas, rotas), `Core/` (Supabase, localização, voz, áudio, push, compras),
  `Models/`, `Features/<Tela>/`, `DesignSystem/`, `Resources/`, `Tests/`.
- Único pacote externo: `supabase-swift`. Preferir APIs Apple (MapKit, Swift Charts, Speech, VisionKit, StoreKit 2).
- Swift 5 language mode (evita fricção de concorrência estrita no ciclo via CI).

## Regras herdadas do app web (NÃO QUEBRAR)
1. **Parser de ações do Guia IA**: sanitizar `[\u200B-\u200D\uFEFF]` e usar exatamente o padrão
   `\[(PREVIEW|NAV|MAP):([^|\]｜]+)[|｜]([^\]]+)\]` (aceita `|` e `｜`). Não simplificar.
2. **Voz**: ao parar o reconhecimento, atualizar a UI e enviar a mensagem primeiro; encerrar
   `AVAudioEngine`/`SFSpeechRecognitionTask` depois, sem bloquear o envio.
3. **Tábua de marés**: dados do gráfico são opcionais enquanto carregam — sempre `if let`/`guard let`, nunca force-unwrap.
4. **GPS**: fallback para `AppConfig.itacareCenter` (-14.2784, -38.9957).
5. **Rotas sugeridas pelo LLM**: só as da whitelist em `AppRoute.llmAllowedPaths` (espelho de `ROTAS_PERMITIDAS`).
6. **Pinos do mapa**: pino grande se `is_partner` ou categoria em praias/cultura/polícia/postos; senão ponto pequeno + nome.
   Logo: `image_url ‖ logo_url ‖ logo ‖ avatar_url ‖ imagem`, prefixar o bucket público se não começar com `http`,
   fallback para o emoji da categoria.

## Guia IA (como funciona no iOS)
- Fluxo: `GuideChatViewModel` → `AgentRouter` (regex local; sem JEV, que exige chave de API) → `GuideContextBuilder`
  (Supabase + Open-Meteo) → Edge Function `llm-chat` (servidor escolhe Gemini→Groq→NVIDIA) → `ActionParser`.
- Prompt em `GuideSystemPrompt` (cópia do `guiaIAConfig.js` do web; ASCII puro). Se mudar no web, atualizar aqui.
- TTS: `gemini-tts` (voz Kore). Entrada de voz: `SFSpeechRecognizer` pt-BR, silêncio de 2 s, `onEnd` antes de parar o hardware.
- Consentimento de IA de terceiros (App Review 5.1.2(i)): `AIConsentStore`; a aba só abre o chat após o aceite.
  Se mudar o que é enviado ou para quem, subir `AIConsentStore.currentVersion` e revisar `AIConsentView`.
- Cuidado ao escrever literais com `\u200B…`: usar texto escapado, nunca os caracteres invisíveis reais.

## Escopo do MVP
Login (e-mail/senha, SMS OTP, Google, Sign in with Apple), Início, Mapa, Guia IA, Surf, Check-in (QR real),
Perfil/XP, Premium via StoreKit 2. Admin e painel do lojista ficam só na web.
Push (notificações, chat, alertas, SOS): base no app desde já; backend (`device_tokens`, `push-send`) depois.

## Fluxo de trabalho
Explicar a lógica antes do código, passos pequenos, uma tela por vez, aguardar OK do usuário entre etapas grandes.
- Caronas ao vivo (`Features/Community/LiveRides*`, `Core/Community/LiveRidesChannel.swift`, `Models/Community/LiveRides.swift`): mesmo canal Realtime Presence do web (`rides_live_channel`, chave = id do usuário, estado `{userId,name,type,lat,lng}`), então web e iOS se enxergam. Opt-in com consentimento (`liveRides.consent.v1`); posição só com a tela aberta (`LocationService.startPrecise/stopPrecise`) e NUNCA publicada sem GPS real; motorista só vê passageiro e vice-versa; bloqueados e estados inválidos filtrados; `close()` faz untrack + removeChannel. Avisos a 150/50/40/30/20 m e "chegou" a 10 m (`ProximityTracker`: após "chegou" não oscila; zera além de 150 m); XP `MEET_RIDE` (ref = id do outro, servidor valida e limita). Print: `liveRides`. Lista de caronas separa Hoje/Agendadas. 
- Delivery (`Features/Delivery`, `Core/Delivery`, `Models/Delivery`; `CommunityHub.delivery`): entregas entre moradores, SEM pagamento (combinam no chat). Fluxo = web: pending → accepted (aceite só vale se ainda `pending`, evita 2 entregadores) → arrived (entregador a ≤250 m da coleta com GPS REAL, nunca o centro da cidade) → in_transit (cliente confirma a retirada) → completed (entregador; distância em linha reta; XP `DELIVERY_COMPLETE` ref = id da entrega, servidor confere) ou canceled (qualquer parte antes da retirada). Pedido exige os dois pontos no mapa (`PlacePickerSheet` + CLGeocoder). Cadastro de entregador SEM verificação de documentos (o web simulava o upload) e o cliente vê "sem verificação"; endereços completos só aparecem depois de aceitar (lista mostra descrição e distâncias). Chat = `ThreadChatView` com `ListingKind.delivery` (`delivery_messages` não tem `receiver_id`; `ChatRoute.counterpartID`), com denunciar/bloquear. Atualiza a cada 5 s. Nota do entregador: só grava `deliveries.rating`; a média no perfil deve ser recalculada no servidor (`Backend/delivery_hardening.sql`, opcional, também valida transições). Restaurantes/cardápios NÃO portados ("em breve"). Prints: `premiumDelivery`, `deliveryActive`.
- App Store (feito): excluir conta (`AccountSection`/`DeleteAccountSheet`, RPC `delete_my_account`; conta Apple reconfirma e chama a Edge Function `apple-revoke` do repo web, secrets APPLE_*), usuários bloqueados com desbloqueio, links legais (`AppConfig.privacyURL/termsURL/supportURL`, páginas em `public/` do repo web), `PrivacyInfo.xcprivacy`. Atalhos sem tela ficam ESCONDIDOS (`HomeView` filtra `isAvailable`; `@+iTAgram` segue escondido). Sem pagamento/Premium StoreKit por ora; não mencionar pagamento externo.
- Telas fora do +iTA abertas pela Home: `StandaloneScreen` (eventos, quiz, atitude) em `Features/Home/StandaloneScreens.swift`; ligar novo atalho = `available: true` + case lá.
- Teia de amigos (`Features/Profile/FriendWebView`): só a rede do usuário. Check-in (`Core/CheckIn`): QR + GPS ≤300 m + 1/dia, XP pelo servidor. Eventos (`Features/Events`): evento pago SEM compra; gratuito marca presença por QR só no dia (`ATTEND_EVENT`). Quiz (`Features/Games`): perguntas copiadas do web, sem Itacoins. Atitude Positiva (`Features/Atitude`): Vaquinhas SÓ divulgação (aviso fixo, sem valores arrecadados), sem "voluntário/apoiar" (eram fake no web), 1 voto por pessoa.
- Admin (`Features/Admin`, `Core/Admin`): só se `profiles.user_type == "admin"`; moderação via RPCs `admin_*` (`Backend/admin_moderation.sql`, checam admin no servidor). NUNCA usar `user_metadata` para autorizar. Finanças/pagamentos/fidelidade ficam na web. Também no painel (`AdminContentRepository`/`AdminContentViewModel`, `Features/Admin/AdminContentViews.swift`): Locais (CRUD de `merchants` + QR de check-in `https://itacare.app/checkin/<id>`), Reivindicações (RPC `approve/reject_merchant_claim`), Promoções (só editar status/texto/excluir; criar cobra Itacoins, fica na web), Clubes (CRUD) e QR de presença no formulário de evento. Os UPDATE/INSERT/DELETE diretos dependem das policies RLS de admin dessas tabelas. Prints: `adminPlaces`, `adminClaims`, `adminFidelity`, `adminReceipts`.
  Também (`AdminBusinessRepository`/`AdminBusinessViewModel`, `Features/Admin/AdminBusinessViews.swift`): **Notas fiscais** (foto da galeria → OCR no aparelho com Apple Vision, sem o OCR de terceiros do web → `ReceiptParser` com os 3 níveis do web → `financial_receipts` + bucket `receipts`; histórico e CSV compartilhável; o CSV escapa aspas e neutraliza `= + - @`), **Fidelidade** (métricas REAIS de `merchant_checkins` por comércio: únicos, voltaram, pico por hora em Bahia, top clientes; o componente do web era só mock, então gasto e "indicações" NÃO existem), **Aviso de promoção** (botão + em Promoções: `merchant_promotions` tipo `push_general` com duração, SEM cobrar iTAcoins e sem agendamento; a Home mostra como alerta; push ainda não existe) e **Portaria** (evento pago: lê o QR do ingresso = id do ingresso, confere em `tickets` que é DESTE evento e chama a RPC `validate_event_ticket`, cuja definição não está versionada em nenhum repo). Finanças/Fidelidade/Portaria dependem das policies RLS de admin. `Backend/financial_receipts.sql` é opcional (dono por nota). Receber PIX (Mercado Pago) segue só na web.
- CI: pushes seguidos CANCELAM a execução anterior; espere o `commit:` do `ci-results` bater antes de empurrar de novo. O workflow gera o artefato `Itacare-simulator` e também o Release `simulador` (link fixo, zip único: `https://github.com/san2h/ita-ios/releases/download/simulador/Itacare-simulator.zip`) para subir no Appetize; o envio automático só roda com o secret `APPETIZE_API_TOKEN`.
- Notificações (sino no topo direito de todas as abas menos o Guia IA, só logado; `Features/Notifications`, `Core/Notifications`, `Models/Notifications`): não há tabela de notificações, como no web: `SupabaseNotificationRepository` junta mensagens recebidas (Serviços/Caronas/Mercado/BnB, últimas 5 por tabela), pedidos de amizade pendentes, convites S.O.S, alertas Salve! (regra de 48 h/notificados da aba Salve!), promoções ativas e reivindicações (admin vê pendentes; dono vê aprovadas/recusadas). Fonte que falha vai para `failedSources` (o painel avisa). Dispensados, "última abertura" e data de aparição de itens sem data ficam em `UserDefaults` por usuário (`NotificationStateStoring`). Atualiza ao abrir, a cada 60 s e ao voltar ao primeiro plano; toque abre a aba/sub-aba (`NotificationKind.destination`, ids = `PremiumSection`). NÃO portados: curtidas/comentários, seguidores, `direct_messages` e banners nativos (push depende do backend `device_tokens`/`push-send`). Prints: `notificationsBell`, `notificationsPanel`.
