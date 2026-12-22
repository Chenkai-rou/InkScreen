"""Check MCP discovery without requesting any screenshots or starting InkScreen."""
import json
import os
from pathlib import Path
import subprocess
import sys


def request(i, method, **params):
    return dict(jsonrpc="2.0", id=i, method=method, params=params)


def main():
    root = Path(__file__).resolve().parents[1]
    default = ("src/Windows/build/ink-reader.exe" if os.name == "nt" else
               "src/Mac/build/root/InkScreen.app/Contents/MacOS/ink-reader")
    reader = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else root / default
    protocol = "2025-03-26"
    messages = [
        request(1, "initialize", protocolVersion=protocol, capabilities={},
                clientInfo={"name": "reader-check", "version": "1"}),
        {"jsonrpc": "2.0", "method": "notifications/initialized"},
        request(2, "tools/list"),
        request(3, "tools/call", name="see_ink", arguments={"frame": "status"}),
        request(4, "tools/call", name="see_ink", arguments={"frame": "invalid"}),
        request(5, "ping"),
    ]
    data = "".join(json.dumps(m) + "\n" for m in messages)
    proc = subprocess.run([str(reader)], input=data, encoding="utf-8",
                          capture_output=True, check=True, timeout=12)
    replies = [json.loads(line) for line in proc.stdout.splitlines()]
    assert [item["id"] for item in replies] == [1, 2, 3, 4, 5]
    init, listing, status, invalid, pong = replies
    assert init["result"]["protocolVersion"] == protocol
    tool, = listing["result"]["tools"]
    assert tool["name"] == "see_ink" and tool["annotations"]["readOnlyHint"]
    modes = tool["inputSchema"]["properties"]["frame"]["enum"]
    assert set(modes) == {"status", "live", "marked", "next"}
    content, = status["result"]["content"]
    assert content["type"] == "text" and content["text"]
    assert invalid["error"]["code"] == -32602
    assert pong["result"] == {}
    print("MCP handshake, tool schema, text-only status, invalid input and ping passed.")


if __name__ == "__main__":
    main()
