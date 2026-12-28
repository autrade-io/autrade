// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// How a finished message leaves the server.
import { mkdir, writeFile, rename } from "node:fs/promises";
import { spawn } from "node:child_process";
import { join } from "node:path";

/**
 * Writes each message as a .eml file into a folder. For tests and set-up.
 * The file is written under a temporary name first, then renamed.
 * @param {string} dir Folder (created with mode 700; files are mode 600).
 * @returns {function(string, string): Promise<void>} send(message, id).
 */
export function spoolSender(dir) {
  return async (message, id) => {
    await mkdir(dir, { recursive: true, mode: 0o700 });
    const tmp = join(dir, `.${id}.tmp`);
    await writeFile(tmp, message, { mode: 0o600 });
    await rename(tmp, join(dir, `${id}.eml`));
  };
}

/**
 * Pipes each message to a sendmail-compatible program, such as msmtp set up
 * with an SMTP relay. `-t` takes the recipient from the To header, which the
 * server sets itself.
 * The program is killed after 30 s.
 * @param {string} [path] Program path (default /usr/sbin/sendmail).
 * @returns {function(string): Promise<void>} Rejects when the program cannot
 *   start or exits with a non-zero code.
 */
export function sendmailSender(path = "/usr/sbin/sendmail") {
  return (message) =>
    new Promise((resolve, reject) => {
      const p = spawn(path, ["-t", "-i"], { stdio: ["pipe", "ignore", "ignore"] });
      const timer = setTimeout(() => p.kill("SIGKILL"), 30_000);
      p.on("error", (e) => { clearTimeout(timer); reject(e); });
      p.on("close", (code) => { clearTimeout(timer); code === 0 ? resolve() : reject(new Error(`sendmail exited ${code}`)); });
      p.stdin.end(message);
    });
}
