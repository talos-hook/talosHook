/* Keccak-256 and the ABI encoding the live tab needs to call Talos contracts. */
(function (root) {
  const RC = [
    0x0000000000000001n, 0x0000000000008082n, 0x800000000000808an, 0x8000000080008000n,
    0x000000000000808bn, 0x0000000080000001n, 0x8000000080008081n, 0x8000000000008009n,
    0x000000000000008an, 0x0000000000000088n, 0x0000000080008009n, 0x000000008000000an,
    0x000000008000808bn, 0x800000000000008bn, 0x8000000000008089n, 0x8000000000008003n,
    0x8000000000008002n, 0x8000000000000080n, 0x000000000000800an, 0x800000008000000an,
    0x8000000080008081n, 0x8000000000008080n, 0x0000000080000001n, 0x8000000080008008n
  ];
  const ROT = [
    [0, 36, 3, 41, 18],
    [1, 44, 10, 45, 2],
    [62, 6, 43, 15, 61],
    [28, 55, 25, 21, 56],
    [27, 20, 39, 8, 14]
  ];

  function rotl(x, n) {
    return ((x << BigInt(n)) | (x >> BigInt(64 - n))) & 0xffffffffffffffffn;
  }

  function keccak256Bytes(message) {
    const rate = 136;
    const state = new Array(25).fill(0n);
    const padded = new Uint8Array(Math.ceil((message.length + 1) / rate) * rate);
    padded.set(message);
    padded[message.length] = 0x01;
    padded[padded.length - 1] |= 0x80;
    for (let offset = 0; offset < padded.length; offset += rate) {
      for (let i = 0; i < rate / 8; i++) {
        let lane = 0n;
        for (let b = 0; b < 8; b++) lane |= BigInt(padded[offset + i * 8 + b]) << BigInt(8 * b);
        state[i] ^= lane;
      }
      const a = state;
      for (let round = 0; round < 24; round++) {
        const c = new Array(5);
        for (let x = 0; x < 5; x++) c[x] = a[x] ^ a[x + 5] ^ a[x + 10] ^ a[x + 15] ^ a[x + 20];
        const d = new Array(5);
        for (let x = 0; x < 5; x++) d[x] = c[(x + 4) % 5] ^ rotl(c[(x + 1) % 5], 1);
        for (let i = 0; i < 25; i++) a[i] ^= d[i % 5];
        const b = new Array(25);
        for (let x = 0; x < 5; x++) {
          for (let y = 0; y < 5; y++) b[y + ((2 * x + 3 * y) % 5) * 5] = rotl(a[x + y * 5], ROT[x][y]);
        }
        for (let x = 0; x < 5; x++) {
          for (let y = 0; y < 5; y++) {
            const i = x + y * 5;
            a[i] = b[i] ^ (~b[((x + 1) % 5) + y * 5] & b[((x + 2) % 5) + y * 5]);
          }
        }
        a[0] ^= RC[round];
      }
    }
    const out = new Uint8Array(32);
    for (let i = 0; i < 4; i++) {
      let lane = state[i];
      for (let b = 0; b < 8; b++) out[i * 8 + b] = Number((lane >> BigInt(8 * b)) & 0xffn);
    }
    return out;
  }

  function hexToBytes(hex) {
    const clean = hex.toLowerCase().replace(/^0x/, "");
    if (clean.length % 2) throw new Error("Odd hex length");
    const out = new Uint8Array(clean.length / 2);
    for (let i = 0; i < out.length; i++) out[i] = parseInt(clean.slice(i * 2, i * 2 + 2), 16);
    return out;
  }

  function bytesToHex(bytes) {
    return Array.from(bytes, (byte) => byte.toString(16).padStart(2, "0")).join("");
  }

  function keccak256(data) {
    const bytes = typeof data === "string" ? new TextEncoder().encode(data) : data;
    return "0x" + bytesToHex(keccak256Bytes(bytes));
  }

  function keccak256Hex(hex) {
    return "0x" + bytesToHex(keccak256Bytes(hexToBytes(hex)));
  }

  function selector(signature) {
    return keccak256(signature).slice(0, 10);
  }

  function splitTypes(source) {
    const parts = [];
    let depth = 0;
    let start = 0;
    for (let i = 0; i < source.length; i++) {
      const char = source[i];
      if (char === "(") depth++;
      else if (char === ")") depth--;
      else if (char === "," && depth === 0) {
        parts.push(source.slice(start, i).trim());
        start = i + 1;
      }
    }
    const last = source.slice(start).trim();
    if (last) parts.push(last);
    return parts;
  }

  function matchParen(source, open) {
    let depth = 0;
    for (let i = open; i < source.length; i++) {
      if (source[i] === "(") depth++;
      else if (source[i] === ")") {
        depth--;
        if (depth === 0) return i;
      }
    }
    throw new Error("Unclosed type");
  }

  function withArray(base, rest) {
    if (!rest) return base;
    const match = rest.match(/^\[(\d*)\](.*)$/);
    if (!match) throw new Error(`Bad array type ${rest}`);
    return withArray({ kind: "array", base, length: match[1] === "" ? null : Number(match[1]) }, match[2]);
  }

  function parseType(input) {
    const source = input.trim();
    if (source.startsWith("(")) {
      const end = matchParen(source, 0);
      return withArray({ kind: "tuple", components: splitTypes(source.slice(1, end)).map(parseType) }, source.slice(end + 1));
    }
    const match = source.match(/^([a-z]+\d*)(.*)$/);
    if (!match) throw new Error(`Bad type ${source}`);
    return withArray({ kind: match[1] }, match[2]);
  }

  function isDynamic(type) {
    if (type.kind === "array") return type.length === null || isDynamic(type.base);
    if (type.kind === "tuple") return type.components.some(isDynamic);
    return type.kind === "bytes" || type.kind === "string";
  }

  function word(value) {
    let n = BigInt(value);
    if (n < 0n) n += 1n << 256n;
    if (n < 0n || n >= 1n << 256n) throw new Error("Word overflow");
    return n.toString(16).padStart(64, "0");
  }

  function encodeElementary(type, value) {
    const kind = type.kind;
    if (kind === "address") {
      const hex = String(value).toLowerCase().replace(/^0x/, "");
      if (!/^[0-9a-f]{40}$/.test(hex)) throw new Error("Enter a 20-byte address");
      return hex.padStart(64, "0");
    }
    if (kind === "bool") return word(value ? 1 : 0);
    const fixedBytes = kind.match(/^bytes(\d+)$/);
    if (fixedBytes) {
      const size = Number(fixedBytes[1]);
      const hex = String(value).toLowerCase().replace(/^0x/, "");
      if (!/^[0-9a-f]*$/.test(hex) || hex.length > size * 2) throw new Error(`${kind} is the wrong length`);
      return hex.padEnd(size * 2, "0").padEnd(64, "0");
    }
    if (kind.startsWith("uint")) {
      const bits = kind === "uint" ? 256 : Number(kind.slice(4));
      const n = BigInt(value);
      if (n < 0n || n >= 1n << BigInt(bits)) throw new Error(`${kind} out of range`);
      return word(n);
    }
    if (kind.startsWith("int")) {
      const bits = kind === "int" ? 256 : Number(kind.slice(3));
      const n = BigInt(value);
      const min = -(1n << BigInt(bits - 1));
      const max = (1n << BigInt(bits - 1)) - 1n;
      if (n < min || n > max) throw new Error(`${kind} out of range`);
      return word(n);
    }
    throw new Error(`Cannot encode ${kind} as a static word`);
  }

  function encodeStatic(type, value) {
    if (type.kind === "tuple") return encodeSequence(type.components, value);
    if (type.kind === "array") {
      if (value.length !== type.length) throw new Error("Fixed array length mismatch");
      return value.map((item) => encodeStatic(type.base, item)).join("");
    }
    return encodeElementary(type, value);
  }

  function encodeDynamic(type, value) {
    if (type.kind === "bytes" || type.kind === "string") {
      const bytes = type.kind === "string" ? new TextEncoder().encode(value) : hexToBytes(value || "0x");
      const hex = bytesToHex(bytes);
      const pad = hex.padEnd(Math.ceil(bytes.length / 32) * 64, "0");
      return word(bytes.length) + pad;
    }
    if (type.kind === "array") {
      return word(value.length) + encodeSequence(value.map(() => type.base), value);
    }
    if (type.kind === "tuple") return encodeSequence(type.components, value);
    throw new Error(`Cannot encode ${type.kind} as dynamic`);
  }

  function encodeSequence(types, values) {
    if (types.length !== values.length) throw new Error("Argument count mismatch");
    let headSize = 0;
    const prepared = types.map((type, index) => {
      if (!isDynamic(type)) {
        const hex = encodeStatic(type, values[index]);
        headSize += hex.length / 2;
        return { dynamic: false, hex };
      }
      headSize += 32;
      return { dynamic: true, type, value: values[index] };
    });
    let offset = headSize;
    let head = "";
    let tail = "";
    for (const item of prepared) {
      if (!item.dynamic) head += item.hex;
      else {
        const encoded = encodeDynamic(item.type, item.value);
        head += word(offset);
        tail += encoded;
        offset += encoded.length / 2;
      }
    }
    return head + tail;
  }

  function argumentTypes(signature) {
    const open = signature.indexOf("(");
    return parseType(signature.slice(open)).components;
  }

  function encodeCall(signature, values) {
    return selector(signature) + encodeSequence(argumentTypes(signature), values);
  }

  function encodeTuple(signature, values) {
    return "0x" + encodeSequence(argumentTypes(signature), values);
  }

  function parseUnits(text, decimals) {
    const source = String(text).trim();
    if (!/^\d+(\.\d+)?$/.test(source)) throw new Error("Enter a plain number");
    const [whole, fraction = ""] = source.split(".");
    if (fraction.length > decimals) throw new Error("Too many decimal places");
    return BigInt(whole + fraction.padEnd(decimals, "0"));
  }

  function sqrtPriceX96(price) {
    const source = String(price).trim();
    if (!/^\d+(\.\d+)?$/.test(source) || Number(source) === 0) throw new Error("Enter a price above zero");
    const [whole, fraction = ""] = source.split(".");
    const scale = 10n ** BigInt(fraction.length);
    const numerator = BigInt(whole + fraction);
    const squared = (numerator * (1n << 192n)) / scale;
    let y = squared;
    let z = (squared >> 1n) + 1n;
    while (z < y) {
      y = z;
      z = (squared / z + z) >> 1n;
    }
    return y;
  }

  function percentToPips(text) {
    const pips = parseUnits(text, 4);
    if (pips > 1_000_000n) throw new Error("A fee cannot be above 100%");
    return pips;
  }

  root.TalosAbi = {
    keccak256,
    keccak256Hex,
    selector,
    encodeCall,
    encodeTuple,
    parseUnits,
    sqrtPriceX96,
    percentToPips
  };
})(typeof globalThis !== "undefined" ? globalThis : this);
