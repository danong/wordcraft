"""Package the Wasm payload so it fits Cloudflare's 25 MiB asset limit."""

import gzip
import shutil
import sys
from pathlib import Path

BOOTSTRAP = """<script>
{
  const request = window.fetch.bind(window);
  const wasmUrl = new URL("index.wasm", document.baseURI).href;
  window.fetch = async (input, options) => {
    if (typeof input !== "string" || new URL(input, document.baseURI).href !== wasmUrl) {
      return request(input, options);
    }
    const compressed = await request(wasmUrl + ".payload", options);
    if (!compressed.ok) throw new Error("Could not load Lexicon TD WebAssembly");
    const stream = compressed.body.pipeThrough(new DecompressionStream("gzip"));
    return new Response(stream, {headers: {
      "Content-Type": "application/wasm",
      "Content-Length": "%d"
    }});
  };
}
</script>
"""


def main(directory: Path) -> None:
    wasm = directory / "index.wasm"
    compressed = directory / "index.wasm.payload"
    html = directory / "index.html"
    marker = '<script src="index.js"></script>'
    source = html.read_text(encoding="utf-8")
    if source.count(marker) != 1:
        raise ValueError("Expected Godot's generated index.js loader")
    size = wasm.stat().st_size
    with wasm.open("rb") as original, compressed.open("wb") as output:
        with gzip.GzipFile(filename="", mode="wb", fileobj=output, compresslevel=6, mtime=0) as archive:
            shutil.copyfileobj(original, archive)
    if compressed.stat().st_size > 25 * 1024 * 1024:
        raise ValueError("WebAssembly payload exceeds Cloudflare's 25 MiB asset limit")
    html.write_text(source.replace(marker, BOOTSTRAP % size + marker), encoding="utf-8")
    wasm.unlink()


if __name__ == "__main__":
    main(Path(sys.argv[1]))
