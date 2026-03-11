# Generate Elixir data modules from source classification files
generate-data:
    python3 scripts/generate_data.py

# Build the project
build: generate-data
    mix compile

# Run tests
test: generate-data
    mix test

# Generate HTML docs
docs:
    mix docs
