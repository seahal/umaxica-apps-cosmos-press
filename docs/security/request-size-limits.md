# Request Size Limits

`RequestBodySizeLimit` rejects JSON and URL-encoded form request bodies larger than 1 MiB before
Rack method override or Rails parameter parsing reads them. It is inserted before
`Rack::MethodOverride`, checks both a declared `Content-Length` and bodies with no usable length
declaration, and reads at most one byte beyond the limit. A declared invalid or negative length
receives the registered `bad-request` Problem Details response. For covered requests, it collapses
repeated slashes and removes a trailing slash from `PATH_INFO` before dispatch; `/` stays `/`.

JSON coverage applies to `application/json` and structured `+json` media types. URL-encoded form
coverage applies to `POST`, `PUT`, `PATCH` and `DELETE` requests with
`application/x-www-form-urlencoded` content. Covered compressed request bodies are rejected as
unsupported because this boundary does not decompress attacker-controlled input; accepting a
compressed format requires a separately bounded decompression contract. Multipart and other upload
content types are intentionally outside this middleware and retain their existing upload-specific
limits.

The 1 MiB value is a Rails-side defense-in-depth limit for JSON endpoints and URL-encoded forms. It
does not replace Cloudflare, proxy, or server ingress limits, and it must not be described as
evidence that those external limits are configured. A client-visible oversize response uses the
registered `urn:umaxica:problem:content-too-large` Problem Details type and `413 Content Too Large`.

The implementation follows the Rails middleware configuration contract:

- https://guides.rubyonrails.org/configuring.html#adding-custom-middleware
- https://rack.github.io/rack/3.2/SPEC_rdoc.html#label-The+Input+Stream

The external edge limit and compressed-request policy remain separate operational verification
items.
