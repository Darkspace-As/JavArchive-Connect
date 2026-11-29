from alembic import context

from javconnect.storage import metadata

connection = context.config.attributes.get("connection")
if connection is None:
    raise RuntimeError("Use the explicit javconnect migration entry point")
context.configure(connection=connection, target_metadata=metadata)
with context.begin_transaction():
    context.run_migrations()
