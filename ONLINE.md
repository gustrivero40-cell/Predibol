# Prueba compartida de PrediBol

Esta propuesta añade una página independiente en `online.html` a la beta web original. Conserva el banco, la actualidad y la partida local. Su clasificación empieza en cero y usa las 40 preguntas complementarias existentes. Los puntos antiguos del dispositivo no se importan. Las dos encuestas son preguntas de opinión, sin vínculo con un calendario oficial.

## Activación

1. En un entorno de prueba, ejecutar `supabase/online.sql` con un rol administrador. Añade un esquema independiente y una función RPC. La transacción se detiene si esos objetos ya existen. No ejecutar el borrador `supabase/schema.sql` para esta versión.
2. Configurar la URL y la clave **publicable** en `online-config.js`. Habilitar autenticación por correo, requerir confirmación y agregar la URL HTTPS exacta de `online.html` a la lista de redirecciones de Supabase Auth. Si se activa en producción, revisar el envío de correos y el aviso de privacidad antes de abrir el registro.
3. Publicar primero desde una rama o entorno de prueba. Entrar desde dos dispositivos con la misma cuenta para comprobar continuidad. Entrar con otra cuenta para verificar que no pueda modificar la de otro jugador. Probar votos duplicados, cierres y que la puntuación solo se calcule con respuestas registradas en el servidor.
4. Después de verificar los dos perfiles móviles, probar instalación y modo sin conexión de la beta original. La sección en línea necesita conexión. La pantalla muestra el alias y puntos a las cuentas autenticadas.

Validaciones locales: `node --test scripts/test_online.mjs`, `node --check online.js` y `node --check online-client.js`. Las pruebas usan solicitudes simuladas. Hay que probar la migración contra PostgreSQL/Supabase antes de aplicarla al proyecto original.

