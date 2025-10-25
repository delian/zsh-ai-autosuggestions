# Research: AI Strategy Module

## Streaming API Responses in zsh with curl

After researching the best methods for handling streaming API responses in `zsh` using `curl`, the recommended approach is to use a `while` loop to read the response line by line.

### Decision
Use a `while` loop with `read` to process the streaming response from the OpenAI API.

### Rationale
This approach is the most robust and widely supported method for handling streaming data in `zsh`. It allows for real-time processing of the response as it arrives, which is essential for the desired user experience.

### Alternatives considered
- **Using a temporary file**: This would introduce unnecessary I/O and would not be as efficient as reading the stream directly.
- **Using a named pipe**: This would be more complex to set up and is not necessary for this use case.
