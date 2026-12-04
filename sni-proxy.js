const fs = require('fs');
const net = require('net');
const path = require('path');

const LISTEN_HOST = '127.0.0.2';
const LISTEN_HOST6 = '::1';
const LISTEN_PORT = 443;
const SOCKS_HOST = '127.0.0.1';
const SOCKS_PORT = 17897;
const LOG_DIR = path.join(__dirname, 'proxy');
const LOG_FILE = path.join(LOG_DIR, 'sni-proxy.log');
const ALLOWED_HOSTS = new Set([
  'aicode.googleapis.com',
  'daily-cloudcode-pa.googleapis.com',
  'cloudcode-pa.googleapis.com',
  'generativelanguage.googleapis.com',
  'oauth2.googleapis.com',
  'www.googleapis.com',
  'play.googleapis.com',
  'lh3.googleusercontent.com',
  'storage.googleapis.com',
]);

fs.mkdirSync(LOG_DIR, { recursive: true });

function log(line) {
  try {
    fs.appendFileSync(LOG_FILE, `${new Date().toISOString()} ${line}\n`);
  } catch (_) {}
}

function parseSNI(buf) {
  try {
    if (buf.length < 5 || buf[0] !== 0x16) return null;
    const recordLen = buf.readUInt16BE(3);
    if (buf.length < 5 + recordLen) return null;

    let p = 5;
    if (buf[p] !== 0x01) return null;
    const hsLen = buf.readUIntBE(p + 1, 3);
    if (buf.length < p + 4 + hsLen) return null;

    p += 4;
    p += 2 + 32;
    const sidLen = buf[p];
    p += 1 + sidLen;
    const csLen = buf.readUInt16BE(p);
    p += 2 + csLen;
    const compLen = buf[p];
    p += 1 + compLen;
    const extLen = buf.readUInt16BE(p);
    p += 2;

    const end = Math.min(p + extLen, buf.length);
    while (p + 4 <= end) {
      const type = buf.readUInt16BE(p);
      const len = buf.readUInt16BE(p + 2);
      p += 4;
      if (type === 0x0000) {
        let q = p;
        const listLen = buf.readUInt16BE(q);
        q += 2;
        const listEnd = Math.min(q + listLen, end);
        while (q + 3 <= listEnd) {
          const nameType = buf[q];
          const nameLen = buf.readUInt16BE(q + 1);
          q += 3;
          if (nameType === 0) {
            return buf.slice(q, q + nameLen).toString('ascii');
          }
          q += nameLen;
        }
      }
      p += len;
    }
  } catch (_) {}
  return null;
}

function connectViaSocks(host, port) {
  return new Promise((resolve, reject) => {
    const socket = net.connect(SOCKS_PORT, SOCKS_HOST);
    let stage = 0;
    let buf = Buffer.alloc(0);

    socket.on('connect', () => {
      socket.write(Buffer.from([5, 1, 0]));
    });

    socket.on('data', (chunk) => {
      buf = Buffer.concat([buf, chunk]);

      if (stage === 0) {
        if (buf.length < 2) return;
        if (buf[0] !== 5 || buf[1] !== 0) {
          socket.destroy();
          reject(new Error('socks5 greeting rejected'));
          return;
        }
        buf = buf.slice(2);
        stage = 1;
        const hostBuf = Buffer.from(host, 'ascii');
        const req = Buffer.concat([
          Buffer.from([5, 1, 0, 3, hostBuf.length]),
          hostBuf,
          Buffer.from([port >> 8, port & 0xff]),
        ]);
        socket.write(req);
        return;
      }

      if (stage === 1) {
        if (buf.length < 4) return;
        const atyp = buf[3];
        let need = 0;
        if (atyp === 1) need = 4 + 4 + 2;
        else if (atyp === 3) {
          if (buf.length < 5) return;
          need = 4 + 1 + buf[4] + 2;
        } else if (atyp === 4) need = 4 + 16 + 2;
        else {
          socket.destroy();
          reject(new Error(`socks5 bad atyp ${atyp}`));
          return;
        }
        if (buf.length < need) return;
        if (buf[1] !== 0) {
          socket.destroy();
          reject(new Error(`socks5 connect failed code ${buf[1]}`));
          return;
        }
        socket.setTimeout(0);
        socket.removeAllListeners('data');
        resolve(socket);
      }
    });

    socket.on('error', reject);
    socket.setTimeout(15000, () => {
      socket.destroy();
      reject(new Error('socks5 timeout'));
    });
  });
}

function handleClient(client) {
  let buf = Buffer.alloc(0);
  let handled = false;

  const fail = (reason) => {
    if (handled) return;
    handled = true;
    log(`drop: ${reason}`);
    client.destroy();
  };

  client.on('error', () => {});
  client.setTimeout(15000, () => fail('sni timeout'));

  client.on('data', (chunk) => {
    if (handled) return;
    buf = Buffer.concat([buf, chunk]);
    if (buf.length > 32768) {
      fail('client hello too large');
      return;
    }

    const host = parseSNI(buf);
    if (!host) return;
    if (!ALLOWED_HOSTS.has(host)) {
      fail(`sni not allowed: ${host}`);
      return;
    }

    client.setTimeout(0);
    handled = true;
    client.pause();
    log(`connect: ${host}:443`);

    connectViaSocks(host, 443)
      .then((upstream) => {
        upstream.on('error', (err) => {
          log(`upstream error ${host}: ${err.message}`);
          upstream.destroy();
          client.destroy();
        });
        client.on('close', () => upstream.destroy());
        upstream.on('close', () => client.destroy());

        upstream.write(buf);
        client.pipe(upstream);
        upstream.pipe(client);
        client.resume();
      })
      .catch((err) => {
        log(`socks failed ${host}: ${err.message}`);
        client.destroy();
      });
  });

  client.on('close', () => {
    if (!handled) log('client closed before sni');
  });
}

function listenOn(host, options) {
  const server = net.createServer(handleClient);
  server.on('error', (err) => {
    log(`listen ${host}:${LISTEN_PORT} failed: ${err.message}`);
    if (host === LISTEN_HOST) process.exit(1);
  });
  server.listen({ port: LISTEN_PORT, host, ...options }, () => {
    log(`listening on ${host}:${LISTEN_PORT}`);
  });
}

listenOn(LISTEN_HOST, {});
listenOn(LISTEN_HOST6, { ipv6Only: true });
