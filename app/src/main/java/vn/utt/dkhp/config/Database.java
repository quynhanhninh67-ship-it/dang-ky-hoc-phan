package vn.utt.dkhp.config;

import com.mysql.cj.jdbc.MysqlDataSource;

import javax.sql.DataSource;
import java.sql.Connection;
import java.sql.SQLException;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.HashMap;
import java.util.Map;

public final class Database {
    private static final Map<String, String> DOTENV = readDotEnv();

    private Database() {
    }

    public static Connection getConnection() throws SQLException {
        return dataSource().getConnection();
    }

    public static DataSource dataSource() {
        String host = setting("DB_HOST");
        int port = parsePort(settingOrDefault("DB_PORT", "3306"));
        String name = setting("DB_NAME");
        String user = setting("DB_APP_USER");
        String password = setting("DB_APP_PASSWORD");
        String url = "jdbc:mysql://" + host + ":" + port + "/" + name
                + "?characterEncoding=UTF-8&serverTimezone=Asia/Ho_Chi_Minh";
        MysqlDataSource dataSource = new MysqlDataSource();
        dataSource.setURL(url);
        dataSource.setUser(user);
        dataSource.setPassword(password);
        return dataSource;
    }

    private static String setting(String name) {
        String value = System.getenv(name);
        if (value == null || value.isBlank()) {
            value = System.getProperty(name);
        }
        if (value == null || value.isBlank()) {
            value = DOTENV.get(name);
        }
        if (value == null || value.isBlank()) {
            throw new IllegalStateException("Missing required database setting: " + name);
        }
        return value;
    }

    private static String settingOrDefault(String name, String defaultValue) {
        String value = System.getenv(name);
        if (value == null || value.isBlank()) {
            value = System.getProperty(name);
        }
        if (value == null || value.isBlank()) {
            value = DOTENV.get(name);
        }
        return value == null || value.isBlank() ? defaultValue : value;
    }

    private static int parsePort(String value) {
        try {
            int port = Integer.parseInt(value);
            if (port < 1 || port > 65535) {
                throw new NumberFormatException();
            }
            return port;
        } catch (NumberFormatException exception) {
            throw new IllegalStateException("DB_PORT must be an integer between 1 and 65535", exception);
        }
    }

    private static Map<String, String> readDotEnv() {
        Path directory = Path.of("").toAbsolutePath();
        for (int depth = 0; directory != null && depth < 3; depth++, directory = directory.getParent()) {
            Path file = directory.resolve(".env");
            if (!Files.isRegularFile(file)) {
                continue;
            }
            Map<String, String> values = new HashMap<>();
            try {
                for (String line : Files.readAllLines(file, StandardCharsets.UTF_8)) {
                    String trimmed = line.trim();
                    if (trimmed.isEmpty() || trimmed.startsWith("#")) {
                        continue;
                    }
                    int separator = trimmed.indexOf('=');
                    if (separator <= 0) {
                        continue;
                    }
                    String key = trimmed.substring(0, separator).trim();
                    String value = trimmed.substring(separator + 1).trim();
                    if (value.length() >= 2 && value.startsWith("\"") && value.endsWith("\"")) {
                        value = value.substring(1, value.length() - 1);
                    } else if (value.length() >= 2 && value.startsWith("'") && value.endsWith("'")) {
                        value = value.substring(1, value.length() - 1);
                    }
                    values.put(key, value);
                }
                return Map.copyOf(values);
            } catch (IOException exception) {
                throw new IllegalStateException("Cannot read database configuration file: " + file, exception);
            }
        }
        return Map.of();
    }
}
