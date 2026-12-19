# veida-zig

Unlimited free AI image generator. Sign in with Google to make pictures and edit your own photos on Veida AI Image v1 with no limit and no card.

`veida-zig` is a zero-dependency Zig 0.14+ SDK for the [Veida AI Unlimited Free AI Image Generator](https://veida.ai/) and the [Veida AI photo editor](https://veida.ai/image/free-ai-photo-editor). It constructs type-safe Streamable HTTP JSON-RPC 2.0 payloads and calls Veida AI's live MCP server at https://veida.ai/api/mcp directly from Zig using `std.http.Client`.

## Why Zig Developers Use `veida-zig`

- **Zero external C or third-party dependencies**: Uses only the Zig standard library (`std.http.Client`, `std.json`, `std.ArrayList`).
- **Direct Streamable HTTP MCP transport**: Works immediately with `list_veida_models`, `find_veida_tool`, `generate_veida_image`, and `check_veida_generation` at https://veida.ai/api/mcp.
- **Full model catalog constants**: Built-in slugs for Veida AI Image v1, GPT Image 2.5, GPT Image 2.6, Nano Banana 2.1, Nano Banana 3, Seedream 5.5, Qwen Image 3, and Grok Imagine Image 2.0.
- **Text-to-image and photo editing**: Switch between `.text_to_image` generation and `.image_to_image` edits with structured aspect-ratio enums (`1:1`, `3:4`, `4:3`, `9:16`, `16:9`).

## Installation

Add `veida-zig` to your `build.zig.zon`:

```bash
zig fetch --save https://github.com/Kirandai/veida-zig/archive/refs/tags/v0.1.0.tar.gz
```

Then wire the module in your `build.zig`:

```zig
const veida_dep = b.dependency("veida", .{
    .target = target,
    .optimize = optimize,
});
exe.root_module.addImport("veida", veida_dep.module("veida"));
```

## Quick Start

```zig
const std = @import("std");
const veida = @import("veida");

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    const client = veida.Client.init(allocator, .{
        .api_key = std.posix.getenv("VEIDA_API_KEY"),
    });

    // Discover public models via Streamable HTTP MCP
    const list_body = try client.buildListModelsMcpPayload(1, .image_to_image);
    defer allocator.free(list_body);
    const models_json = try client.postMcp(list_body);
    defer allocator.free(models_json);
    std.debug.print("{s}\n", .{models_json});

    // Build a structured photo-editing payload for Veida AI Image v1
    const edit_body = try client.buildGenerateMcpPayload(2, .{
        .prompt = "Warm golden-hour rim light while preserving subject details",
        .model = veida.ModelCatalog.veida_v1,
        .scene = .image_to_image,
        .aspect_ratio = .portrait_3_4,
        .image_url = "https://example.com/photo.jpg",
    });
    defer allocator.free(edit_body);
    std.debug.print("Ready MCP payload: {s}\n", .{edit_body});
}
```

## Testing

```bash
zig build test
```

## Links & Endpoints

- Web Generator & Unlimited Free Tier: [Veida AI Unlimited Free AI Image Generator](https://veida.ai/)
- Online Photo Editing Workspace: [Veida AI photo editor](https://veida.ai/image/free-ai-photo-editor)
- Image Studio Hub: https://veida.ai/image
- Plans & Full Model Coverage: https://veida.ai/pricing
- Hosted Streamable HTTP MCP Server: https://veida.ai/api/mcp
- Machine-Readable Specification: https://veida.ai/llms.txt
- Open-Source Local stdio MCP Bridge: https://github.com/Kirandai/veida-mcp-bridge

## License

MIT
