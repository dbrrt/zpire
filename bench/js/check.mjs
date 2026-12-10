// Check bench/authority.der with node:crypto: parse, issuer name, validity, signature.
import { readFileSync } from "node:fs";
import { X509Certificate } from "node:crypto";

const iters = 5000;
const warmup = 1000;
const samples = 5;
const now = new Date(1_700_000_001 * 1000);

function check(der) {
  const cert = new X509Certificate(der);
  if (cert.issuer !== cert.subject) throw new Error("issuer");
  if (now < cert.validFromDate || now > cert.validToDate) throw new Error("validity");
  if (!cert.verify(cert.publicKey)) throw new Error("signature");
  return cert.raw.length;
}

function median(values) {
  values.sort((a, b) => a - b);
  return values[(values.length / 2) | 0];
}

const der = readFileSync("bench/authority.der");
let sink = check(der);
for (let i = 0; i < warmup; i++) sink += check(der);
const timings = [];
for (let s = 0; s < samples; s++) {
  const start = process.hrtime.bigint();
  for (let i = 0; i < iters; i++) sink += check(der);
  const elapsed = process.hrtime.bigint() - start;
  timings.push(Number(elapsed / BigInt(iters)));
}
if (sink === 0) process.exit(1);
console.log(`node:crypto,${process.versions.node},${median(timings)}`);
