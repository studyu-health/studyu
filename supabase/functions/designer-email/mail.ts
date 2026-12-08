import nodemailer from "nodemailer";

const messages = {
  en: {
    invite: [
      "StudyU study invitation",
      "You have been invited to collaborate on a StudyU study. Open this link to review the invitation within seven days.",
    ],
    verify: [
      "Verify your StudyU email",
      "Open this link to verify your email address in StudyU Designer within 30 minutes.",
    ],
    change: [
      "Confirm your new StudyU email",
      "Open this link to confirm your new email address in StudyU Designer within 30 minutes.",
    ],
  },
  de: {
    invite: [
      "Einladung zu einer StudyU-Studie",
      "Sie wurden zur Mitarbeit an einer StudyU-Studie eingeladen. Öffnen Sie diesen Link innerhalb von sieben Tagen, um die Einladung anzusehen.",
    ],
    verify: [
      "StudyU-E-Mail-Adresse bestätigen",
      "Öffnen Sie diesen Link innerhalb von 30 Minuten, um Ihre E-Mail-Adresse in StudyU Designer zu bestätigen.",
    ],
    change: [
      "Neue StudyU-E-Mail-Adresse bestätigen",
      "Öffnen Sie diesen Link innerhalb von 30 Minuten, um Ihre neue E-Mail-Adresse in StudyU Designer zu bestätigen.",
    ],
  },
  ko: {
    invite: [
      "StudyU 연구 초대",
      "StudyU 연구에 공동 작업자로 초대되었습니다. 7일 이내에 이 링크를 열어 초대를 확인하세요.",
    ],
    verify: [
      "StudyU 이메일 주소 확인",
      "30분 이내에 이 링크를 열어 StudyU Designer에서 이메일 주소를 확인하세요.",
    ],
    change: [
      "새 StudyU 이메일 주소 확인",
      "30분 이내에 이 링크를 열어 StudyU Designer에서 새 이메일 주소를 확인하세요.",
    ],
  },
};

export async function sendMail(
  to: string,
  action: "invite" | "verify" | "change",
  token: string,
  locale?: string,
) {
  const designerUrl = new URL(Deno.env.get("DESIGNER_EMAIL_URL")!);
  const link = new URL(`/email/${action}`, designerUrl);
  link.searchParams.set("token", token);
  const language = locale?.split(/[-_]/)[0].toLowerCase();
  const [subject, description] =
    messages[language === "de" || language === "ko" ? language : "en"][action];
  const host = Deno.env.get("DESIGNER_SMTP_HOST");
  const from = Deno.env.get("DESIGNER_SMTP_FROM");
  const port = Number(Deno.env.get("DESIGNER_SMTP_PORT") ?? "587");
  const user = Deno.env.get("DESIGNER_SMTP_USER");
  const pass = Deno.env.get("DESIGNER_SMTP_PASSWORD");
  if (
    !host || !from || !Number.isInteger(port) || Boolean(user) !== Boolean(pass)
  ) {
    throw new Error("Configure the Designer SMTP relay");
  }
  const transport = nodemailer.createTransport({
    host,
    port,
    secure: port === 465,
    requireTLS: port !== 465 &&
      Deno.env.get("DESIGNER_SMTP_ALLOW_PLAINTEXT") !== "true",
    auth: user && pass ? { user, pass } : undefined,
    connectionTimeout: 5000,
    greetingTimeout: 5000,
    socketTimeout: 10000,
  });
  await transport.sendMail({
    from,
    to: { name: "", address: to },
    subject,
    text: `${description}\n\n${link.href}`,
  });
}
