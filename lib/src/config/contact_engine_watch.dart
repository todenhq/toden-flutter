import 'contact_engine_answer.dart';
import 'contact_engine_model.dart';

// ─── A WhatsApp code Core may still text instead ─────────────────────────────
//
// Core's automatic SMS fallback (E2E K-WEB-SMS-SWITCH): `accepted` means
// WhatsApp took the message, not that it arrived, and Core texts the code by
// itself when no delivery report comes in time. Until a status read names
// SMS the step keeps asking, with backoff ([kWhatsappWatchDelaysMs], a
// minute over the same 10 polls), so it can say so and drop "Text me
// instead" before the person asks for a second SMS. Mirrors the web SDK's
// lib/contact-engine-store.ts and React Native's lib/contact-engine-watch.ts.

/// The waits before each poll of such a code: 3 s four times, then backing
/// off, 60 s in all.
const List<int> kWhatsappWatchDelaysMs = [
  3000, 3000, 3000, 3000, 6000, 6000, 6000, 9000, 9000, 12000, //
];

/// A WhatsApp code in engine mode that Core has not (yet) texted instead.
bool watchesWhatsapp(EngineState s) =>
    s.isEngine && s.serverChannel == 'whatsapp' && !s.smsFallback;

/// The delivery may still change: pending, unknown, or a WhatsApp code Core
/// may still text instead.
bool deliveryOpen(EngineState s) {
  final status = s.delivery?.status;
  return status == DeliveryStatus.pending ||
      status == DeliveryStatus.unknown ||
      (status == DeliveryStatus.accepted && watchesWhatsapp(s));
}
