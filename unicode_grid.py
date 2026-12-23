import requests

def print_unicode_grid(doc_url):
    """
    Fetches a Google Doc (published as plain text), parses Unicode characters with coordinates,
    and prints the grid representation.
    """
    # Step 1: Retrieve document content
    response = requests.get(doc_url)
    if response.status_code != 200:
        raise Exception("Failed to fetch document")
    lines = response.text.strip().splitlines()

    # Step 2: Parse character and coordinates
    coords = []
    max_x, max_y = 0, 0
    for line in lines:
        parts = line.strip().split()
        if len(parts) < 3:
            continue
        char = parts[0]
        x, y = int(parts[1]), int(parts[2])
        coords.append((char, x, y))
        max_x, max_y = max(max_x, x), max(max_y, y)

    # Step 3: Build grid filled with spaces
    grid = [[" " for _ in range(max_x + 1)] for _ in range(max_y + 1)]

    # Step 4: Place characters
    for char, x, y in coords:
        grid[y][x] = char

    # Step 5: Print grid
    for row in grid:
        print("".join(row))

# Example usage - replace with your actual Google Doc URL
if __name__ == "__main__":
    # Add your Google Doc URL here (must be published as plain text)
    doc_url = input("Enter the Google Doc URL (published as plain text): ")
    print_unicode_grid(doc_url)
