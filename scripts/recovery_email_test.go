package recoveryemail

import (
	"bytes"
	"html"
	"html/template"
	"os"
	"path/filepath"
	"regexp"
	"runtime"
	"strings"
	"testing"
)

// GoTrue renders both subjects and bodies with html/template and no FuncMap.
// Run from the repository root: go test scripts/recovery_email_test.go
func TestRecoveryEmail(t *testing.T) {
	_, filename, _, _ := runtime.Caller(0)
	root := filepath.Dir(filepath.Dir(filename))
	read := func(path string) string {
		data, err := os.ReadFile(filepath.Join(root, path))
		if err != nil {
			t.Fatal(err)
		}
		return string(data)
	}
	bodySource := read("supabase/templates/password-recovery.html")
	if bodySource != read("designer_v2/web/email/password-recovery.html") {
		t.Fatal("hosted and local recovery templates differ")
	}
	config := read("supabase/config.toml")
	match := regexp.MustCompile(`(?m)^subject = '(.*)'$`).FindStringSubmatch(config)
	if len(match) != 2 {
		t.Fatal("expected the recovery subject as one TOML literal string")
	}
	subject := template.Must(template.New("subject").Parse(match[1]))
	body := template.Must(template.New("body").Parse(bodySource))
	cases := []struct {
		name                      string
		metadata                  map[string]any
		language, subject, button string
	}{
		{"English", map[string]any{"locale": "en"}, "en", "Reset your StudyU password", "Choose a new password"},
		{"German", map[string]any{"locale": "de"}, "de", "Setze dein StudyU-Passwort zurück", "Neues Passwort wählen"},
		{"Korean", map[string]any{"locale": "ko"}, "ko", "StudyU 비밀번호 재설정", "새 비밀번호 설정"},
		{"nil metadata", nil, "en", "Reset your StudyU password", "Choose a new password"},
		{"missing", map[string]any{}, "en", "Reset your StudyU password", "Choose a new password"},
		{"null", map[string]any{"locale": nil}, "en", "Reset your StudyU password", "Choose a new password"},
		{"unsupported", map[string]any{"locale": "fr"}, "en", "Reset your StudyU password", "Choose a new password"},
		{"empty", map[string]any{"locale": ""}, "en", "Reset your StudyU password", "Choose a new password"},
		{"number", map[string]any{"locale": 42}, "en", "Reset your StudyU password", "Choose a new password"},
		{"boolean", map[string]any{"locale": true}, "en", "Reset your StudyU password", "Choose a new password"},
		{"array", map[string]any{"locale": []string{"de"}}, "en", "Reset your StudyU password", "Choose a new password"},
		{"object", map[string]any{"locale": map[string]any{"language": "de"}}, "en", "Reset your StudyU password", "Choose a new password"},
		{"markup", map[string]any{"locale": `<script>alert(1)</script>`}, "en", "Reset your StudyU password", "Choose a new password"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			const url = "https://auth.example.test/verify?token=example&type=recovery"
			const email = `<script>alert(1)</script>@example.test`
			data := map[string]any{"Data": tc.metadata, "Email": email, "ConfirmationURL": url, "SiteURL": "https://designer.example.test"}
			var subjectOutput, bodyOutput bytes.Buffer
			if err := subject.Execute(&subjectOutput, data); err != nil {
				t.Fatal(err)
			}
			if err := body.Execute(&bodyOutput, data); err != nil {
				t.Fatal(err)
			}
			if subjectOutput.String() != tc.subject {
				t.Fatalf("subject = %q; want %q", subjectOutput.String(), tc.subject)
			}
			rendered := bodyOutput.String()
			for _, want := range []string{`<html lang="` + tc.language + `">`, "<title>" + tc.subject + "</title>", tc.button, "https://designer.example.test/email/studyu-logo.png"} {
				if !strings.Contains(rendered, want) {
					t.Errorf("body lacks %q", want)
				}
			}
			if strings.Contains(rendered, email) || strings.Contains(rendered, "<script>") || strings.Contains(rendered, "{{") {
				t.Error("body contains unsafe markup or an unrendered template action")
			}
			links := regexp.MustCompile(`<a href="([^"]+)"`).FindAllStringSubmatch(rendered, -1)
			if len(links) != 2 {
				t.Fatalf("got %d action links; want button and fallback", len(links))
			}
			for _, link := range links {
				if html.UnescapeString(link[1]) != url {
					t.Error("recovery link differs from GoTrue's ConfirmationURL")
				}
			}
		})
	}
}
