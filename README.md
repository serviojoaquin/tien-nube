# Vidriera web conectada a Tiendanube

Esta demo muestra productos desde la pagina publica:

https://desarrolloweb4.mitiendanube.com/productos/

## Ejecutar

Desde esta carpeta:

```powershell
powershell -ExecutionPolicy Bypass -File .\server.ps1
```

Luego abrir:

```text
http://localhost:3000
```

Si el puerto 3000 ya esta ocupado:

```powershell
$env:PORT=3011; powershell -ExecutionPolicy Bypass -File .\server.ps1
```

El endpoint local `/api/products` obtiene nombre, imagen, precio y link del producto desde Tiendanube. El boton **Comprar** abre la ficha original del producto en la tienda.
