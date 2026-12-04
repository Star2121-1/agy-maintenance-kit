const fs = require('fs');
const net = require('net');
const path = require('path');

const LISTEN_HOST = '127.0.0.1';
const LISTEN_PORT = 443;
const UPSTREAM_HOST = '127.0.0.1';
const UPSTREAM_PORT = 444;
const LOG_DIR = path.join(__dirname, 'proxy');
const LOG_FILE = path.join(LOG_DIR, 'steampp-bridge.log');

fs.mkdirSync(LOG_DIR, { recursive: true });

function log(line) {
  try {
    fs.appendFileSync(LOG_FILE, `${new Date().toISOString()} ${line}\n`);
  } catch (_) {}
}

function checkUpstream() {
  return new Promise((resolve) => {
    const socket = net.connect(UPSTREAM_PORT, UPSTREAM_HOST);
    let done = false;
    const finish = (ok) => {
      if (done) return;
      done = true;
      socket.destroy();
      resolve(ok);
    };
    socket.setTimeout(1500, () => finish(false));
    socket.on('connect', () => finish(true));
    socket.on('error', () => finish(false));
  });
}

async function main() {
  if (!(await checkUpstream())) {
    log(`upstream ${UPSTREAM_HOST}:${UPSTREAM_PORT} not available; bridge not started`);
    process.exit(1);
  }

  const server = net.createServer((client) => {
    const upstream = net.connect(UPSTREAM_PORT, UPSTREAM_HOST);
    client.on('error', () => upstream.destroy());
    upstream.on('error', () => client.destroy());
    client.on('close', () => upstream.destroy());
    upstream.on('close', () => client.destroy());
    upstream.setTimeout(5000, () => {
      log('upstream connection timed out');
      upstream.destroy();
      client.destroy();
    });
    upstream.on('connect', () => upstream.setTimeout(0));
    client.pipe(upstream);
    upstream.pipe(client);
  });

  server.on('error', (err) => {
    if (err.code === 'EADDRINUSE') {
      log(`${LISTEN_HOST}:${LISTEN_PORT} already in use; bridge not needed`);
      process.exit(0);
    }
    log(`server error: ${err.message}`);
    process.exit(1);
  });

  server.listen(LISTEN_PORT, LISTEN_HOST, () => {
    log(`listening on ${LISTEN_HOST}:${LISTEN_PORT} -> ${UPSTREAM_HOST}:${UPSTREAM_PORT}`);
  });

  let misses = 0;
  setInterval(async () => {
    if (await checkUpstream()) {
      misses = 0;
      return;
    }
    misses++;
    if (misses >= 3) {
      log(`upstream ${UPSTREAM_HOST}:${UPSTREAM_PORT} gone; exiting`);
      process.exit(0);
    }
  }, 10000);
}

main();
