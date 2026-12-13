/// Phase-2 fiscal integration (TRA VFD / KRA eTIMS / URA EFRIS).
///
/// Deliberately unimplemented in v1. A fiscal service must only ever return
/// verification data supplied by an approved tax-authority integration —
/// never typed in by hand, never fabricated. Every method throws until that
/// integration exists.
abstract class FiscalService {
  Future<bool> get isConnected;
  Future<void> connect();

  /// Submits a recorded sale for fiscal signing. Returns the fiscal fields
  /// (device id, serial, verification code, QR payload) from the authority.
  Future<Map<String, String>> fiscalizeSale(int saleId);
}

class Phase2FiscalService implements FiscalService {
  @override
  Future<bool> get isConnected async => false;

  @override
  Future<void> connect() {
    throw UnimplementedError('Phase 2 — TRA integration required');
  }

  @override
  Future<Map<String, String>> fiscalizeSale(int saleId) {
    throw UnimplementedError('Phase 2 — TRA integration required');
  }
}
