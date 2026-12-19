//! Zero-dependency Zig SDK for Veida AI image generation, photo editing,
//! and Streamable HTTP MCP (Model Context Protocol) JSON-RPC requests.
//!
//! Homepage: https://veida.ai/
//! MCP Endpoint: https://veida.ai/api/mcp

const std = @import("std");

pub const DEFAULT_BASE_URL = "https://veida.ai";
pub const DEFAULT_MCP_URL = "https://veida.ai/api/mcp";

pub const Scene = enum {
    text_to_image,
    image_to_image,

    pub fn asApiString(self: Scene) []const u8 {
        return switch (self) {
            .text_to_image => "text-to-image",
            .image_to_image => "image-to-image",
        };
    }
};

pub const AspectRatio = enum {
    square,
    portrait_3_4,
    landscape_4_3,
    portrait_9_16,
    landscape_16_9,

    pub fn asApiString(self: AspectRatio) []const u8 {
        return switch (self) {
            .square => "1:1",
            .portrait_3_4 => "3:4",
            .landscape_4_3 => "4:3",
            .portrait_9_16 => "9:16",
            .landscape_16_9 => "16:9",
        };
    }
};

pub const ModelCatalog = struct {
    pub const veida_v1 = "veida-ai-image-v1";
    pub const gpt_image_2_5 = "gpt-image-2-5";
    pub const gpt_image_2_6 = "gpt-image-2-6";
    pub const nano_banana_2_1 = "nano-banana-2-1";
    pub const nano_banana_3 = "nano-banana-3";
    pub const seedream_5_5 = "seedream-5-5";
    pub const qwen_image_3 = "qwen-image-3";
    pub const grok_imagine_2 = "grok-imagine-image-2-0";
};

pub const GenerateRequest = struct {
    prompt: []const u8,
    model: []const u8 = ModelCatalog.veida_v1,
    scene: Scene = .text_to_image,
    aspect_ratio: AspectRatio = .square,
    image_url: ?[]const u8 = null,
};

pub const ClientConfig = struct {
    base_url: []const u8 = DEFAULT_BASE_URL,
    mcp_url: []const u8 = DEFAULT_MCP_URL,
    api_key: ?[]const u8 = null,
    anon_id: ?[]const u8 = null,
};

pub const Client = struct {
    allocator: std.mem.Allocator,
    config: ClientConfig,

    pub fn init(allocator: std.mem.Allocator, config: ClientConfig) Client {
        return .{
            .allocator = allocator,
            .config = config,
        };
    }

    /// Build a JSON-RPC 2.0 `tools/list` request body for https://veida.ai/api/mcp.
    pub fn buildMcpToolsListPayload(self: Client, request_id: u64) ![]u8 {
        return std.fmt.allocPrint(
            self.allocator,
            "{{\"jsonrpc\":\"2.0\",\"id\":{d},\"method\":\"tools/list\",\"params\":{{}}}}",
            .{request_id},
        );
    }

    /// Build a JSON-RPC 2.0 `tools/call` payload invoking `list_veida_models`.
    pub fn buildListModelsMcpPayload(self: Client, request_id: u64, scene: ?Scene) ![]u8 {
        if (scene) |s| {
            return std.fmt.allocPrint(
                self.allocator,
                "{{\"jsonrpc\":\"2.0\",\"id\":{d},\"method\":\"tools/call\",\"params\":{{\"name\":\"list_veida_models\",\"arguments\":{{\"scene\":\"{s}\"}}}}}}",
                .{ request_id, s.asApiString() },
            );
        }
        return std.fmt.allocPrint(
            self.allocator,
            "{{\"jsonrpc\":\"2.0\",\"id\":{d},\"method\":\"tools/call\",\"params\":{{\"name\":\"list_veida_models\",\"arguments\":{{}}}}}}",
            .{request_id},
        );
    }

    /// Build a JSON-RPC 2.0 `tools/call` payload invoking `generate_veida_image`.
    pub fn buildGenerateMcpPayload(self: Client, request_id: u64, req: GenerateRequest) ![]u8 {
        var out = std.ArrayList(u8).init(self.allocator);
        errdefer out.deinit();
        const w = out.writer();

        try w.print(
            "{{\"jsonrpc\":\"2.0\",\"id\":{d},\"method\":\"tools/call\",\"params\":{{\"name\":\"generate_veida_image\",\"arguments\":{{\"prompt\":",
            .{request_id},
        );
        try std.json.stringify(req.prompt, .{}, w);
        try w.writeAll(",\"model\":");
        try std.json.stringify(req.model, .{}, w);
        try w.writeAll(",\"scene\":");
        try std.json.stringify(req.scene.asApiString(), .{}, w);
        try w.writeAll(",\"aspect_ratio\":");
        try std.json.stringify(req.aspect_ratio.asApiString(), .{}, w);
        if (req.image_url) |img| {
            try w.writeAll(",\"image_url\":");
            try std.json.stringify(img, .{}, w);
        }
        try w.writeAll("}}}}");
        return out.toOwnedSlice();
    }

    /// Execute an HTTP POST against the Streamable HTTP MCP endpoint.
    pub fn postMcp(self: Client, payload: []const u8) ![]u8 {
        var http_client = std.http.Client{ .allocator = self.allocator };
        defer http_client.deinit();

        var response_body = std.ArrayList(u8).init(self.allocator);
        errdefer response_body.deinit();

        var extra_headers_buf: [3]std.http.Header = undefined;
        var header_count: usize = 0;
        extra_headers_buf[header_count] = .{ .name = "accept", .value = "application/json, text/event-stream" };
        header_count += 1;

        var auth_buf: ?[]u8 = null;
        defer if (auth_buf) |b| self.allocator.free(b);

        if (self.config.api_key) |key| {
            auth_buf = try std.fmt.allocPrint(self.allocator, "Bearer {s}", .{key});
            extra_headers_buf[header_count] = .{ .name = "authorization", .value = auth_buf.? };
            header_count += 1;
        } else if (self.config.anon_id) |anon| {
            extra_headers_buf[header_count] = .{ .name = "x-anon-id", .value = anon };
            header_count += 1;
        }

        const result = try http_client.fetch(.{
            .location = .{ .url = self.config.mcp_url },
            .method = .POST,
            .payload = payload,
            .headers = .{
                .content_type = .{ .override = "application/json" },
            },
            .extra_headers = extra_headers_buf[0..header_count],
            .response_storage = .{ .dynamic = &response_body },
        });

        if (result.status != .ok) {
            return error.UnexpectedHttpStatus;
        }
        return response_body.toOwnedSlice();
    }
};

test "buildMcpToolsListPayload formats valid JSON-RPC 2.0" {
    const client = Client.init(std.testing.allocator, .{});
    const body = try client.buildMcpToolsListPayload(1);
    defer std.testing.allocator.free(body);

    try std.testing.expectEqualStrings(
        "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/list\",\"params\":{}}",
        body,
    );
}

test "buildListModelsMcpPayload filters image-to-image scene" {
    const client = Client.init(std.testing.allocator, .{});
    const body = try client.buildListModelsMcpPayload(2, .image_to_image);
    defer std.testing.allocator.free(body);

    try std.testing.expect(std.mem.indexOf(u8, body, "\"name\":\"list_veida_models\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, body, "\"scene\":\"image-to-image\"") != null);
}

test "buildGenerateMcpPayload escapes quotes and preserves photo edit url" {
    const client = Client.init(std.testing.allocator, .{});
    const body = try client.buildGenerateMcpPayload(3, .{
        .prompt = "Studio \"clean\" lighting on subject",
        .model = ModelCatalog.nano_banana_3,
        .scene = .image_to_image,
        .aspect_ratio = .portrait_3_4,
        .image_url = "https://example.com/portrait.jpg",
    });
    defer std.testing.allocator.free(body);

    try std.testing.expect(std.mem.indexOf(u8, body, "\"name\":\"generate_veida_image\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, body, "Studio \\\"clean\\\" lighting") != null);
    try std.testing.expect(std.mem.indexOf(u8, body, "\"aspect_ratio\":\"3:4\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, body, "\"image_url\":\"https://example.com/portrait.jpg\"") != null);
}

test "ModelCatalog slugs are non-empty" {
    try std.testing.expect(ModelCatalog.veida_v1.len > 0);
    try std.testing.expect(ModelCatalog.gpt_image_2_5.len > 0);
    try std.testing.expect(ModelCatalog.gpt_image_2_6.len > 0);
    try std.testing.expect(ModelCatalog.nano_banana_3.len > 0);
    try std.testing.expect(ModelCatalog.seedream_5_5.len > 0);
}
