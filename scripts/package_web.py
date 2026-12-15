"""Package the Wasm and game data payloads so it fits Cloudflare's 25 MiB asset limit."""

import gzip
import json
import shutil
import sys
from pathlib import Path

BOOTSTRAP = """<script>
{
  const request = window.fetch.bind(window);
  const payloads = new Map(Object.entries(%s).map(([name, headers]) =>
    [new URL(name, document.baseURI).href, headers]));
  window.fetch = async (input, options) => {
    const headers = typeof input === "string" && payloads.get(new URL(input, document.baseURI).href);
    if (!headers) return request(input, options);
    const compressed = await request(new URL(input, document.baseURI).href + ".payload", options);
    if (!compressed.ok) throw new Error("Could not load Wordcraft payload");
    return new Response(compressed.body.pipeThrough(new DecompressionStream("gzip")), {headers});
  };
}
</script>
"""


# Godot reports asynchronous IndexedDB errors through its export's error callback.
ENGINE_START = "const engine = new Engine(GODOT_CONFIG);"
STORAGE_FEEDBACK = """// Read back the official start from the same IDBFS store used by Godot.
window.wordcraftOfficialSaved = async (directory, date, id) => {
  const check = () => new Promise((resolve) => {
    const open = indexedDB.open('/userfs');
    open.onerror = () => resolve(false);
    open.onsuccess = () => {
      const db = open.result;
      try {
        const tx = db.transaction('FILE_DATA', 'readonly');
        const store = tx.objectStore('FILE_DATA');
        const campaign = store.get(directory + '/campaign.json');
        const profile = store.get(directory + '/profile.json');
        tx.onabort = () => resolve(false);
        tx.oncomplete = () => {
          try {
            const read = (request) => JSON.parse(new TextDecoder().decode(request.result.contents)).data;
            const checkpoint = read(campaign);
            const registration = read(profile).official[date];
            resolve(checkpoint.attempt === id && checkpoint.daily.official === true &&
              checkpoint.daily.date === date && registration.id === id &&
              registration.ruleset === checkpoint.daily.ruleset);
          } catch {
            resolve(false);
          }
        };
      } catch {
        resolve(false);
      } finally {
        db.close();
      }
    };
  });
  const deadline = performance.now() + 5000;
  do {
    const confirmed = await Promise.race([check(), new Promise((resolve) => setTimeout(resolve, 250, false))]);
    if (confirmed) return true;
    await new Promise((resolve) => setTimeout(resolve, 100));
  } while (performance.now() < deadline);
  return false;
};
GODOT_CONFIG.onPrintError = (...args) => {
  console.error(...args);
  if (String(args[0]).startsWith('Failed to save IDB file system:')) {
    window.dispatchEvent(new Event('wordcraft-storage-failed'));
  }
};
"""


def main(directory: Path) -> None:
    html = directory / "index.html"
    marker = '<script src="index.js"></script>'
    source = html.read_text(encoding="utf-8")
    if source.count(marker) != 1 or source.count(ENGINE_START) != 1:
        raise ValueError("Expected Godot's generated index.js loader")
    payloads = {}
    for name, content_type in (("index.wasm", "application/wasm"),
                               ("index.pck", "application/octet-stream")):
        asset = directory / name
        payloads[name] = {"Content-Type": content_type, "Content-Length": str(asset.stat().st_size)}
        with asset.open("rb") as original, (directory / f"{name}.payload").open("wb") as output:
            with gzip.GzipFile(filename="", mode="wb", fileobj=output, compresslevel=6, mtime=0) as archive:
                shutil.copyfileobj(original, archive)
        asset.unlink()
    source = source.replace("user-scalable=no", "viewport-fit=contain")
    source = source.replace("</head>", "<style>canvas{touch-action:none}body{overscroll-behavior:none}</style></head>")
    keyboard = "GODOT_CONFIG.experimentalVK = matchMedia('(pointer: coarse)').matches;\n"
    source = source.replace(ENGINE_START, STORAGE_FEEDBACK + keyboard + ENGINE_START)
    html.write_text(source.replace(marker, BOOTSTRAP % json.dumps(payloads) + marker), encoding="utf-8")
    for asset in directory.rglob("*"):
        if asset.is_file() and asset.stat().st_size > 25 * 1024 * 1024:
            raise ValueError(f"{asset} exceeds Cloudflare's 25 MiB asset limit")


if __name__ == "__main__":
    main(Path(sys.argv[1]))
