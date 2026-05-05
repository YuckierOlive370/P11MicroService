-- Tabla de ejemplo para demostrar persistencia (Prueba 11.4)
CREATE TABLE IF NOT EXISTS registros_practica (
    id          SERIAL PRIMARY KEY,
    descripcion TEXT        NOT NULL,
    creado_en   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Datos iniciales
INSERT INTO registros_practica (descripcion) VALUES
    ('Registro inicial - creado al iniciar el stack'),
    ('Practica 11 - Persistencia con volumenes Docker'),
    ('Este registro sobrevive a docker-compose down');
