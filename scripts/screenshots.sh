#!/usr/bin/env bash
# Instala o app no simulador e tira um print de cada aba, em modo claro e escuro.
# Uso: scripts/screenshots.sh <udid> <caminho/Itacare.app> <pasta-de-saida>
set -euo pipefail

UDID="$1"
APP="$2"
OUT="$3"
BUNDLE_ID="com.itacare.app"
TABS=(home map guide premium profile)
SCREENS=(login loginPhone loginCode register registerCode forgotPassword onboardingPremium onboardingFree profileSignedOut profileSignedIn mapPins mapDetail mapList guideConsent guideChat guideChatLoading homeSample homeSampleBottom homeEmpty profileDashboard profileDashboardBottom premiumSurf premiumSurfBottom premiumDelivery deliveryActive premiumLocked premiumClubs clubInfoPaid clubChat premiumServices premiumRides premiumMarket premiumRentals premiumSalve threadChat liveRides friendWeb checkInSuccess checkInTooFar quizLevels eventsSample eventDetail atitudeSample atitudePoll atitudeLeague adminSample adminPlaces adminClaims adminFidelity adminReceipts notificationsBell notificationsPanel loyalty)

mkdir -p "$OUT"
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b
xcrun simctl install "$UDID" "$APP"
# Localização simulada em Itacaré, já autorizada (evita o alerta de permissão no print).
xcrun simctl privacy "$UDID" grant location "$BUNDLE_ID" || true
xcrun simctl location "$UDID" set -14.2790,-38.9960 || true
xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 \
  --cellularMode active --cellularBars 4 --wifiBars 3 || true

for mode in light dark; do
  xcrun simctl ui "$UDID" appearance "$mode"
  for tab in "${TABS[@]}"; do
    xcrun simctl terminate "$UDID" "$BUNDLE_ID" 2>/dev/null || true
    xcrun simctl launch "$UDID" "$BUNDLE_ID" -screenshotTab "$tab" >/dev/null
    if [ "$tab" = "map" ]; then sleep 9; else sleep 4; fi
    xcrun simctl io "$UDID" screenshot --type=png "$OUT/${tab}-${mode}.png"
    echo "📸 ${tab}-${mode}.png"
  done
done

# Telas isoladas (login, cadastro, onboarding...) — modo claro: as de autenticação forçam o escuro.
xcrun simctl ui "$UDID" appearance light
for screen in "${SCREENS[@]}"; do
  xcrun simctl terminate "$UDID" "$BUNDLE_ID" 2>/dev/null || true
  xcrun simctl launch "$UDID" "$BUNDLE_ID" -screenshotScreen "$screen" >/dev/null
  case "$screen" in map*) sleep 8 ;; *) sleep 4 ;; esac
  xcrun simctl io "$UDID" screenshot --type=png "$OUT/screen-${screen}.png"
  echo "📸 screen-${screen}.png"
done
