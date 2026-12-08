#!/usr/bin/env node
const fs = require("fs");
const os = require("os");
const path = require("path");
const cp = require("child_process");
const cfgFile = path.join(process.env.XDG_CONFIG_HOME || path.join(os.homedir(), ".config"), "dotfiles", "ntfy");
const cfg = {};
try {
  for (const line of fs.readFileSync(cfgFile, "utf8").split("\n")) {
    const m = line.match(/^\s*(NTFY_[A-Z_]+)=(.*)$/);
    if (m) cfg[m[1]] = m[2].trim().replace(/^(["'])(.*)\1$/, "$2");
  }
} catch {}
const get = (k, d = "") => process.env[k] || cfg[k] || d;
const topic = get("NTFY_TOPIC");
if (!topic) process.exit(0);
let input = {};
try {
  input = JSON.parse(fs.readFileSync(0, "utf8") || "{}");
} catch {}
function lastText(file) {
  let lines = [];
  try {
    lines = fs.readFileSync(file, "utf8").trim().split("\n");
  } catch {
    return "";
  }
  for (let i = lines.length - 1; i >= 0; i--) {
    let e;
    try {
      e = JSON.parse(lines[i]);
    } catch {
      continue;
    }
    const content = e.message && e.message.content;
    if (e.type === "assistant" && Array.isArray(content)) {
      const text = content.filter((c) => c.type === "text").map((c) => c.text).join("\n").trim();
      if (text) return text;
    }
  }
  return "";
}
const ev = input.hook_event_name;
const home = os.homedir();
let dir = input.cwd || process.cwd();
if (dir === home || dir.startsWith(home + "/")) dir = "~" + dir.slice(home.length); // only a leading home
const where = `${os.hostname().split(".")[0]}:${dir}`;
let msg;
if (ev === "Notification") {
  if (input.notification_type === "idle_prompt" || /waiting for your input/i.test(input.message || "")) process.exit(0);
  msg = { title: `Claude needs you · ${where}`, message: input.message || "Claude is waiting for you", priority: 4, tags: ["bell"] };
} else if (ev === "Stop") {
  if (input.stop_hook_active) process.exit(0);
  let text = input.last_assistant_message || lastText(input.transcript_path) || "Finished";
  if (text.length > 400) text = text.slice(0, 400) + "…";
  msg = { title: `Claude is done · ${where}`, message: text, priority: 3, tags: ["white_check_mark"] };
} else {
  process.exit(0);
}
const body = JSON.stringify({ topic, ...msg });
const conf = ['header = "Content-Type: application/json"', `data = ${JSON.stringify(body)}`];
const token = get("NTFY_TOKEN");
if (token) conf.push(`header = ${JSON.stringify(`Authorization: Bearer ${token}`)}`);
const url = get("NTFY_URL", "https://ntfy.sh").replace(/\/+$/, "");
try {
  const c = cp.spawn(process.env.NTFY_CURL || "curl", ["-fsS", "-m", "15", "-K", "-", url],
    { detached: true, stdio: ["pipe", "ignore", "ignore"] });
  c.on("error", () => {});
  c.stdin.on("error", () => {});
  c.stdin.end(conf.join("\n") + "\n");
  c.unref();
} catch {}
