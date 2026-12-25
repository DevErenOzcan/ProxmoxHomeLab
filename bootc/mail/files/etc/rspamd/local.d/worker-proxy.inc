# Postfix's milter (main.cf smtpd_milters): every message is scanned here.
milter = yes;
bind_socket = "127.0.0.1:11332";
timeout = 120s;
upstream "local" {
  default = yes;
  self_scan = yes;
}
