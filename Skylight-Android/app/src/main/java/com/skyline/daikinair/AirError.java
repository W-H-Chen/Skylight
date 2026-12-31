package com.skyline.daikinair;

/** Stable keys only. Never expose device payloads, exception strings or personal data. */
final class AirError extends Exception {
    private static final long serialVersionUID = 1L;
    final String code;
    AirError(String code) { super(code); this.code = code; }
    static AirError invalid() { return new AirError("invalid"); }
}
