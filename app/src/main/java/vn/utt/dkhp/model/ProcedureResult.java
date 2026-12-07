package vn.utt.dkhp.model;

public record ProcedureResult(
        Long registrationId,
        String code,
        String message) {
    public boolean succeeded() {
        return "THANH_CONG".equals(code) || "DA_XU_LY".equals(code);
    }
}
