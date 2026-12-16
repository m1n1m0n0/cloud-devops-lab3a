# Step 1: Use the official Nginx Alpine image
FROM nginx:alpine

# Step 2: Copy website files into Nginx
COPY invalid-folder/ /usr/share/nginx/html/

# Step 3: Document the application port
EXPOSE 80
