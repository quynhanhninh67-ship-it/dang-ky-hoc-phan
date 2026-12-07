package vn.utt.dkhp.service;

public final class AuthenticationException extends Exception {
    public AuthenticationException() {
        super("Tên đăng nhập hoặc mật khẩu không đúng.");
    }
}
