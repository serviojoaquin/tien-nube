const STORE_URL = "https://desarrolloweb4.mitiendanube.com/productos/";
const BASE_URL = "https://desarrolloweb4.mitiendanube.com";

let cache = {
  expiresAt: 0,
  products: []
};

function decodeHtml(value = "") {
  return value
    .replace(/&amp;/g, "&")
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, "'")
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/\s+/g, " ")
    .trim();
}

function absolutize(url = "") {
  if (!url) return "";
  if (url.startsWith("//")) return `https:${url}`;
  if (url.startsWith("/")) return `${BASE_URL}${url}`;
  return url;
}

function firstMatch(html, pattern) {
  return html.match(pattern)?.[1] || "";
}

function bestImageFromSrcset(srcset = "") {
  const images = srcset
    .split(",")
    .map((entry) => {
      const [url, width = "0w"] = entry.trim().split(/\s+/);
      return {
        url: absolutize(url),
        width: Number(width.replace(/\D/g, "")) || 0
      };
    })
    .filter((image) => image.url);

  images.sort((a, b) => b.width - a.width);
  return images[0]?.url || "";
}

function getLink(block, className) {
  const beforeClass = firstMatch(block, new RegExp(`<a[^>]+href="([^"]+)"[^>]+class="[^"]*${className}[^"]*"`, "s"));
  const afterClass = firstMatch(block, new RegExp(`<a[^>]+class="[^"]*${className}[^"]*"[^>]+href="([^"]+)"`, "s"));
  return absolutize(beforeClass || afterClass);
}

function parseProducts(html) {
  const blocks = html.match(/<div class="js-item-product[\s\S]*?(?=<div class="js-item-product|\n\s*<\/section>|<footer)/g) || [];

  return blocks
    .map((block) => {
      const link = getLink(block, "item-link") || getLink(block, "js-product-item-image-link-private");
      const name = decodeHtml(firstMatch(block, /<div[^>]+class="[^"]*js-item-name[^"]*"[^>]*>([\s\S]*?)<\/div>/));
      const price = decodeHtml(firstMatch(block, /<span[^>]+class="[^"]*js-price-display[^"]*"[^>]*>([\s\S]*?)<\/span>/));
      const srcset = decodeHtml(firstMatch(block, /srcset="([^"]+)"/) || firstMatch(block, /data-srcset="([^"]+)"/));

      return {
        name,
        price: price || "Consultar",
        image: bestImageFromSrcset(srcset),
        link
      };
    })
    .filter((product) => product.name && product.link);
}

export default async function handler(request, response) {
  response.setHeader("Cache-Control", "s-maxage=300, stale-while-revalidate=600");
  response.setHeader("Content-Type", "application/json; charset=utf-8");

  try {
    if (Date.now() < cache.expiresAt && cache.products.length) {
      return response.status(200).json({
        products: cache.products,
        cached: true,
        source: STORE_URL
      });
    }

    const storeResponse = await fetch(STORE_URL, {
      headers: {
        "User-Agent": "Mozilla/5.0 Tiendanube Product Showcase"
      }
    });

    if (!storeResponse.ok) {
      throw new Error(`Tiendanube respondio con estado ${storeResponse.status}`);
    }

    const html = await storeResponse.text();
    const products = parseProducts(html);

    cache = {
      expiresAt: Date.now() + 5 * 60 * 1000,
      products
    };

    return response.status(200).json({
      products,
      cached: false,
      source: STORE_URL
    });
  } catch (error) {
    return response.status(502).json({
      products: [],
      error: "No se pudieron obtener los productos.",
      detail: error.message
    });
  }
}
