"use strict";

const { spawn } = require("child_process");
const net = require("net");

const port = Number(process.env.PORT) > 0 ? Number(process.env.PORT) : 3780;

// 查出正在监听该端口的进程。Windows 用 netstat，Linux/macOS 用 lsof。
function findListeners() {
  if (process.platform === "win32") {
    return new Promise(function (resolve) {
      const child = spawn("netstat", ["-ano", "-p", "tcp"], { windowsHide: true });
      let output = "";
      child.stdout.on("data", function (chunk) { output += chunk.toString(); });
      child.on("close", function () {
        const pids = {};
        output.split(/\r?\n/).forEach(function (line) {
          const parts = line.trim().split(/\s+/);
          if (parts.length < 5 || parts[0] !== "TCP" || parts[3] !== "LISTENING") return;
          const matched = /:(\d+)$/.exec(parts[1]);
          if (matched && Number(matched[1]) === port) pids[parts[4]] = true;
        });
        resolve(Object.keys(pids));
      });
      child.on("error", function () { resolve([]); });
    });
  }
  return new Promise(function (resolve) {
    const child = spawn("lsof", ["-nP", "-t", "-iTCP:" + port, "-sTCP:LISTEN"]);
    let output = "";
    child.stdout.on("data", function (chunk) { output += chunk.toString(); });
    child.on("close", function () {
      const pids = {};
      output.split(/\r?\n/).forEach(function (line) {
        const pid = line.trim();
        if (/^\d+$/.test(pid)) pids[pid] = true;
      });
      resolve(Object.keys(pids));
    });
    child.on("error", function () { resolve([]); });
  });
}

function killPid(pid) {
  return new Promise(function (resolve) {
    const args = process.platform === "win32" ? ["/PID", pid, "/F"] : ["-9", pid];
    const command = process.platform === "win32" ? "taskkill" : "kill";
    const child = spawn(command, args, { windowsHide: true });
    child.on("close", function () { resolve(); });
    child.on("error", function () { resolve(); });
  });
}

function portBusy() {
  return new Promise(function (resolve) {
    const socket = net.connect({ host: "127.0.0.1", port: port });
    const done = function (busy) {
      socket.removeAllListeners();
      socket.destroy();
      resolve(busy);
    };
    socket.once("connect", function () { done(true); });
    socket.once("error", function () { done(false); });
  });
}

async function main() {
  const pids = await findListeners();
  if (pids.length === 0) {
    console.log("端口 " + port + " 当前没有正在运行的服务。");
  } else {
    for (const pid of pids) {
      console.log("停止占用端口 " + port + " 的进程 " + pid);
      await killPid(pid);
    }
    for (let i = 0; i < 20; i += 1) {
      if (!(await portBusy())) break;
      await new Promise(function (resolve) { setTimeout(resolve, 150); });
    }
  }
  console.log("重新启动服务...");
  const child = spawn(process.execPath, ["server.js"], {
    stdio: "inherit",
    env: process.env,
  });
  child.on("exit", function (code) { process.exit(code == null ? 1 : code); });
}

main().catch(function (error) {
  console.error(error);
  process.exit(1);
});
