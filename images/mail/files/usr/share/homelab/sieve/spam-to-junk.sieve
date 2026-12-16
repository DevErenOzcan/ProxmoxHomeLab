# Mail rspamd marked as spam (milter_headers, X-Spam: Yes) goes to Junk.
require ["fileinto"];
if header :is "X-Spam" "Yes" {
  fileinto "Junk";
  stop;
}
