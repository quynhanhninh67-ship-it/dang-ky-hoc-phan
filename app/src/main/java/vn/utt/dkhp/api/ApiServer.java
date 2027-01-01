package vn.utt.dkhp.api;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import vn.utt.dkhp.config.Database;
import vn.utt.dkhp.model.ProcedureResult;
import vn.utt.dkhp.model.UserSession;
import vn.utt.dkhp.orm.AcademicOrm;
import vn.utt.dkhp.repository.JdbcAccountRepository;
import vn.utt.dkhp.repository.StaffRepository;
import vn.utt.dkhp.repository.StaffCatalog;
import vn.utt.dkhp.service.AuthenticationException;
import vn.utt.dkhp.service.AuthenticationService;

import java.io.IOException;
import java.net.InetSocketAddress;
import java.net.URLDecoder;
import java.nio.charset.StandardCharsets;
import java.util.*;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** API Java dùng DB thật; chạy song song với Swing, chỉ phục vụ máy local/demo. */
public final class ApiServer implements AutoCloseable {
    private static final ObjectMapper JSON = new ObjectMapper();
    private final AcademicOrm orm;
    private final HttpServer server;
    private final ExecutorService executor = Executors.newFixedThreadPool(8);
    private final AuthenticationService auth = new AuthenticationService(new JdbcAccountRepository());

    public ApiServer(String host, int port) throws IOException {
        orm = new AcademicOrm();
        try {
            server = HttpServer.create(new InetSocketAddress(host, port), 32);
        } catch (IOException e) {
            orm.close();
            executor.shutdownNow();
            throw e;
        }
        server.setExecutor(executor);
        server.createContext("/",this::handle);
        server.start();
    }

    public int port() { return server.getAddress().getPort(); }

    public static void main(String[] args) throws IOException {
        String host = System.getenv().getOrDefault("API_HOST","127.0.0.1");
        int port = Integer.parseInt(System.getenv().getOrDefault("API_PORT","8080"));
        ApiServer api = new ApiServer(host,port);
        Runtime.getRuntime().addShutdownHook(new Thread(api::close));
        System.out.println("DT04 API listening on " + host + ":" + api.port() + " /openapi.json");
    }

    private void handle(HttpExchange e) throws IOException {
        try {
            e.getResponseHeaders().set("Cache-Control","no-store");
            e.getResponseHeaders().set("X-Content-Type-Options","nosniff");
            String path=e.getRequestURI().getPath(), method=e.getRequestMethod();
            
if (method.equals("GET") && path.equals("/")) {
    try (var in = ApiServer.class.getResourceAsStream("/web/index.html")) {
        if (in == null) {
            send(e, 404, Map.of("error", "Website chưa được tạo."));
            return;
        }
        byte[] html = in.readAllBytes();
        e.getResponseHeaders().set(
            "Content-Type", "text/html; charset=utf-8");
        e.sendResponseHeaders(200, html.length);
        e.getResponseBody().write(html);
    }
    return;
}

            if (path.equals("/health") && method.equals("GET")) {
                try (var c=Database.getConnection()) {
                    boolean ok=c.isValid(2);
                    send(e,ok?200:503,Map.of("status",ok?"UP":"DOWN"));
                }
                return;
            }
            if (path.equals("/openapi.json") && method.equals("GET")) {
                try (var in=ApiServer.class.getResourceAsStream("/openapi.json")) {
                    if(in==null) throw new IllegalStateException("Missing openapi.json");
                    raw(e,200,in.readAllBytes());
                }
                return;
            }
            Set<String> gets=Set.of("/api/terms","/api/sections","/api/registrations",
        "/api/timetable","/api/grades","/api/gpa",
        "/api/me","/api/staff/report","/api/staff/gpa",
"/api/staff/audit","/api/staff/accounts",
"/api/staff/lecturer-classes",
"/api/staff/roster",
"/api/staff/catalogs",
"/api/staff/catalog");        Set<String> posts=Set.of(
    "/api/register",
    "/api/drop",
    "/api/staff/enter-grade",
  "/api/staff/publish",
"/api/staff/save",
"/api/staff/remove",
"/api/staff/add-hold",
"/api/staff/lift-hold",
"/api/staff/adjust-grade",
"/api/staff/term-phase",
"/api/staff/close-term");
            if(!gets.contains(path) && !posts.contains(path)) {
                send(e,404,Map.of("error","Không tìm thấy API.")); return;
            }
            if (gets.contains(path) && !method.equals("GET") ||
                    posts.contains(path) && !method.equals("POST")) {
                e.getResponseHeaders().set("Allow",gets.contains(path)?"GET":"POST");
                send(e,405,Map.of("error","Sai phương thức HTTP.")); return;
            }
            UserSession user=authenticate(e);
            Map<String,String> q=query(e.getRequestURI().getRawQuery());
            String term=q.get("term");
            switch(path) {
                    case "/api/me" -> send(e,200,Map.of(
        "role",user.role().name()));
case "/api/staff/lecturer-classes" -> send(e,200,
    new StaffRepository(user).load(StaffCatalog.LECTURER_CLASSES));
                    case "/api/staff/roster" -> {
    long section = Long.parseLong(q.getOrDefault("sectionId","0"));
    if(section <= 0) throw new IllegalArgumentException();

    send(e,200,new StaffRepository(user).roster(section));
}

case "/api/staff/enter-grade" -> {
    JsonNode b = body(e);

    new StaffRepository(user).enterGrade(
        positiveInteger(b,"registrationId"),
        new java.math.BigDecimal(requiredString(b,"qt")),
        new java.math.BigDecimal(requiredString(b,"thi")),
        Math.toIntExact(positiveInteger(b,"attempt")),
        b.path("note").asText("")
    );

    send(e,200,Map.of(
        "code","THANH_CONG",
        "message","Lưu điểm thành công."
    ));
}

case "/api/staff/publish" -> {
    JsonNode b = body(e);

    var r = new StaffRepository(user).publish(
        positiveInteger(b,"sectionId")
    );

    send(e,r.ok()?200:409,r);
}
 case "/api/staff/catalogs" -> {
    List<Object> catalogs = new ArrayList<>();

    for (StaffCatalog c : StaffCatalog.values()) {
        if (!c.allows(user.role())) continue;

        catalogs.add(Map.of(
            "name", c.name(),
            "title", c.title,
            "keys", c.keys,
            "editable", c.editable(),
            "canDelete", c.canDelete,
            "createFields", c.editFields(true),
            "updateFields", c.editFields(false)
        ));
    }

    send(e,200,catalogs);
}

case "/api/staff/catalog" -> {
    StaffCatalog c = StaffCatalog.valueOf(
        q.getOrDefault("name","")
    );

    if (!c.allows(user.role()))
        throw new SecurityException();

    send(e,200,new StaffRepository(user).load(c));
}

case "/api/staff/save" -> {
    JsonNode b = body(e);

    StaffCatalog c = StaffCatalog.valueOf(
        requiredString(b,"catalog")
    );

    if (!c.allows(user.role()) || !c.editable())
        throw new SecurityException();

    Object[] key = b.path("key").isNull() ||
        b.path("key").isMissingNode()
        ? null
        : JSON.convertValue(b.get("key"),Object[].class);

    if (key != null && key.length != c.keys.size())
        throw new IllegalArgumentException();

    Map<String,String> input = new LinkedHashMap<>();

    b.path("values").fields().forEachRemaining(
        f -> input.put(
            f.getKey(),f.getValue().asText("")
        )
    );

    char[] password = b.path("password")
        .asText("").toCharArray();

    try {
        new StaffRepository(user).save(
            c,key,input,password
        );

        send(e,200,Map.of(
            "message","Lưu dữ liệu thành công."
        ));
    } finally {
        Arrays.fill(password,'\0');
    }
}

case "/api/staff/remove" -> {
    JsonNode b = body(e);

    StaffCatalog c = StaffCatalog.valueOf(
        requiredString(b,"catalog")
    );

    if (!c.allows(user.role()) || !c.canDelete)
        throw new SecurityException();

    Object[] key = JSON.convertValue(
        b.get("key"),Object[].class
    );

    if (key == null || key.length != c.keys.size())
        throw new IllegalArgumentException();

    new StaffRepository(user).remove(c,key);

    send(e,200,Map.of(
        "message","Xóa dữ liệu thành công."
    ));
}
case "/api/staff/add-hold" -> {
    JsonNode b = body(e);

    new StaffRepository(user).addHold(
        positiveInteger(b,"studentId"),
        requiredString(b,"type"),
        requiredString(b,"reason"),
        b.path("until").asText("")
    );

    send(e,200,Map.of(
        "message","Khóa đăng ký thành công."
    ));
}

case "/api/staff/lift-hold" -> {
    JsonNode b = body(e);

    new StaffRepository(user).liftHold(
        positiveInteger(b,"holdId")
    );

    send(e,200,Map.of(
        "message","Gỡ khóa thành công."
    ));
}

case "/api/staff/adjust-grade" -> {
    JsonNode b = body(e);

    var r = new StaffRepository(user).adjust(
        positiveInteger(b,"registrationId"),
        new java.math.BigDecimal(requiredString(b,"qt")),
        new java.math.BigDecimal(requiredString(b,"thi")),
        requiredString(b,"reason")
    );

    send(e,r.ok()?200:409,r);
}

case "/api/staff/term-phase" -> {
    JsonNode b = body(e);

    var r = new StaffRepository(user).phase(
        positiveInteger(b,"termId"),
        requiredString(b,"phase")
    );

    send(e,r.ok()?200:409,r);
}

case "/api/staff/close-term" -> {
    JsonNode b = body(e);

    var r = new StaffRepository(user).closeTerm(
        positiveInteger(b,"termId")
    );

    send(e,r.ok()?200:409,r);
}
case "/api/staff/report" -> send(e,200,
        new StaffRepository(user).load(StaffCatalog.REPORT));

case "/api/staff/gpa" -> send(e,200,
        new StaffRepository(user).load(StaffCatalog.GPA));

case "/api/staff/audit" -> send(e,200,
        new StaffRepository(user).load(StaffCatalog.AUDIT));

case "/api/staff/accounts" -> send(e,200,
        new StaffRepository(user).load(StaffCatalog.ACCOUNT));
                case "/api/terms" -> send(e,200,orm.terms(user));
                case "/api/sections" -> send(e,200,orm.sections(user,term,q.get("q")));
                case "/api/registrations" -> send(e,200,orm.history(user,term));
                case "/api/timetable" -> send(e,200,orm.timetable(user,term));
                case "/api/grades" -> send(e,200,orm.grades(user,term));
                case "/api/gpa" -> send(e,200,orm.gpa(user));
                case "/api/register" -> {
                    JsonNode b=body(e);
                    long section=positiveInteger(b,"sectionId");
                    if(section>Integer.MAX_VALUE) throw new IllegalArgumentException();
                    String key=requiredString(b,"requestId");
                    UUID uuid=UUID.fromString(key);
                    if(!uuid.toString().equalsIgnoreCase(key)) throw new IllegalArgumentException();
                    result(e,orm.register(user,(int)section,uuid));
                }
                case "/api/drop" -> {
                    JsonNode b=body(e);
                    result(e,orm.drop(user,positiveInteger(b,"registrationId"),requiredString(b,"reason")));
                }
                default -> send(e,404,Map.of("error","Không tìm thấy API."));
            }
        } catch (AuthenticationException ex) {
            e.getResponseHeaders().set("WWW-Authenticate","Basic realm=\"DT04 demo\", charset=\"UTF-8\"");
            send(e,401,Map.of("error","Sai tài khoản hoặc mật khẩu."));
        } catch (SecurityException ex) {
            send(e,403,Map.of("error","Không có quyền thực hiện."));
        } catch (IllegalArgumentException | com.fasterxml.jackson.core.JsonProcessingException ex) {
            ex.printStackTrace();
            send(e,400,Map.of("error","Tham số hoặc JSON không hợp lệ."));
        } catch (Exception ex) {
            // Không trả SQL, stack trace, password hay config qua HTTP.
            System.err.println("DT04 request failed: "+ex.getClass().getSimpleName());
            send(e,500,Map.of("error","Không thể xử lý yêu cầu."));
        } finally { e.close(); }
    }

    private UserSession authenticate(HttpExchange e) throws Exception {
        String h=e.getRequestHeaders().getFirst("Authorization");
        if(h==null || !h.regionMatches(true,0,"Basic ",0,6) || h.length()>2048)
            throw new AuthenticationException();
        String pair;
        try { pair=new String(Base64.getDecoder().decode(h.substring(6)),StandardCharsets.UTF_8); }
        catch(IllegalArgumentException ex){ throw new AuthenticationException(); }
        int i=pair.indexOf(':');
        if(i<=0) throw new AuthenticationException();
        return auth.authenticate(pair.substring(0,i),pair.substring(i+1));
    }

    private static Map<String,String> query(String raw) {
        Map<String,String> q=new HashMap<>();
        if(raw==null || raw.isEmpty()) return q;
        if(raw.length()>4096) throw new IllegalArgumentException();
        for(String item:raw.split("&")) {
            String[] pair=item.split("=",2);
            q.put(URLDecoder.decode(pair[0],StandardCharsets.UTF_8),
                    pair.length==1?"":URLDecoder.decode(pair[1],StandardCharsets.UTF_8));
        }
        return q;
    }

    private static JsonNode body(HttpExchange e) throws IOException {
        String type=e.getRequestHeaders().getFirst("Content-Type");
        if(type==null || !type.toLowerCase(Locale.ROOT).startsWith("application/json"))
            throw new IllegalArgumentException();
        byte[] data=e.getRequestBody().readNBytes(16385);
        if(data.length>16384) throw new IllegalArgumentException();
        JsonNode b=JSON.readTree(data);
        if(b==null || !b.isObject()) throw new IllegalArgumentException();
        return b;
    }

    private static long positiveInteger(JsonNode b,String field) {
        JsonNode n=b.get(field);
        if(n==null || !n.isIntegralNumber() || !n.canConvertToLong() || n.asLong()<=0)
            throw new IllegalArgumentException();
        return n.asLong();
    }
    private static String requiredString(JsonNode b,String field) {
        JsonNode n=b.get(field);
        if(n==null || !n.isTextual() || n.asText().isBlank()) throw new IllegalArgumentException();
        return n.asText();
    }

    private static void result(HttpExchange e,ProcedureResult result) throws IOException {
        send(e,result.succeeded()?200:409,result);
    }
    private static void send(HttpExchange e,int status,Object object) throws IOException {
        raw(e,status,JSON.writeValueAsBytes(object));
    }
    private static void raw(HttpExchange e,int status,byte[] bytes) throws IOException {
        e.getResponseHeaders().set("Content-Type","application/json; charset=utf-8");
        e.sendResponseHeaders(status,bytes.length);
        e.getResponseBody().write(bytes);
    }

    @Override public void close() {
        server.stop(0);
        executor.shutdownNow();
        orm.close();
    }
}
