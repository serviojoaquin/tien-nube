const productsEl = document.querySelector("#products");
const statusEl = document.querySelector("#status");
const countEl = document.querySelector("#hero-count");
const sourceEl = document.querySelector("#source");
const refreshButton = document.querySelector("#refresh");

function escapeHtml(value = "") {
  return value
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#039;");
}

function productTemplate(product) {
  const image = product.image || "https://images.unsplash.com/photo-1542291026-7eec264c27ff?auto=format&fit=crop&w=900&q=80";
  const name = escapeHtml(product.name);
  const price = escapeHtml(product.price);
  const link = escapeHtml(product.link);

  return `
    <article class="product-card">
      <a class="product-image-wrap" href="${link}" target="_blank" rel="noopener" aria-label="Abrir ${name}">
        <img class="product-image" src="${escapeHtml(image)}" alt="${name}" loading="lazy">
      </a>
      <div class="product-info">
        <h3 class="product-name">${name}</h3>
        <span class="old-price">$ 53.498</span>
        <div class="product-meta">
          <span class="price">${price}</span>
          <span class="discount">32% OFF</span>
        </div>
        <span class="shipping-label">Envio gratis</span>
        <a class="buy-button" href="${link}" target="_blank" rel="noopener">Comprar</a>
      </div>
    </article>
  `;
}

function setLoading(isLoading) {
  refreshButton.disabled = isLoading;
  refreshButton.textContent = isLoading ? "Actualizando..." : "Actualizar";
}

async function loadProducts() {
  setLoading(true);
  statusEl.classList.remove("error");
  statusEl.textContent = "Cargando productos desde Tiendanube...";

  try {
    const response = await fetch("/api/products");
    const contentType = response.headers.get("content-type") || "";

    if (!contentType.includes("application/json")) {
      throw new Error("La API no devolvio JSON. Revisa la funcion /api/products en Vercel.");
    }

    const data = await response.json();

    if (!response.ok) {
      throw new Error(data.detail || data.error || "No se pudieron obtener los productos.");
    }

    countEl.textContent = data.products.length;
    sourceEl.textContent = data.cached ? "Datos desde cache temporal." : "Datos actualizados desde Tiendanube.";

    if (!data.products.length) {
      productsEl.innerHTML = `<div class="empty">No hay productos publicados para mostrar.</div>`;
      statusEl.textContent = "Sin productos disponibles por ahora.";
      return;
    }

    productsEl.innerHTML = data.products.map(productTemplate).join("");
    statusEl.textContent = `${data.products.length} producto${data.products.length === 1 ? "" : "s"} listo${data.products.length === 1 ? "" : "s"} para comprar.`;
  } catch (error) {
    countEl.textContent = "0";
    sourceEl.textContent = "";
    productsEl.innerHTML = `<div class="empty">Revisa la conexion con Tiendanube y volve a intentar.</div>`;
    statusEl.textContent = error.message;
    statusEl.classList.add("error");
  } finally {
    setLoading(false);
  }
}

document.querySelector(".search").addEventListener("submit", (event) => {
  event.preventDefault();
  document.querySelector("#catalog").scrollIntoView({ behavior: "smooth" });
});

refreshButton.addEventListener("click", loadProducts);
loadProducts();
