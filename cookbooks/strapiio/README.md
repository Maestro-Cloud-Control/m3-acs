# Name: Strapi.io

## Short description:
### Open-source headless CMS for building customizable APIs and managing content.

## Description:
### Strapi.io is a developer-friendly, highly extensible headless CMS solution that allows you to create robust APIs with minimal effort. It provides a fully customizable content management system with an intuitive admin panel for managing content and users. Strapi supports multiple databases, such as MongoDB, PostgreSQL, MySQL, and SQLite, and allows seamless integration with front-end frameworks like React, Vue.js, and Angular. With its plugin-based architecture and extensible codebase, you have full control over your project, from backend design to API endpoints, making it ideal for modern web and mobile development.

## Requirements:
- A supported database for storage (PostgreSQL).
- Git credentials (access token) for initial setup and configuration.

## Instructions:
### Before deploying Strapi, you need to configure PostgreSQL as the database backend. You can either set up PostgreSQL manually or use a PostgreSQL PaaS (Platform-as-a-Service) provider for convenience. After PostgreSQL is created, execute the following SQL commands to create a separate user and database for Strapi:
```
CREATE DATABASE strapi;
CREATE USER strapi WITH PASSWORD '<strapi user password>';
GRANT ALL PRIVILEGES ON DATABASE strapi TO strapi;
```
### Once the database is ready, you can proceed with Strapi's setup and specify credentials for . If you are deploying a project from Git, you need to specify the Git repository URL, username, and a personal access token during the setup wizard. This will allow Strapi to clone your project and initialize it successfully.
### After instance created you can login to instance and make `sudo su strapi` to switch to strapi user. in `.strapi` you can find script `update_cms.sh` that can help you to update content from Git repository. 
