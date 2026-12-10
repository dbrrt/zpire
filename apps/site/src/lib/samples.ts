export const installCommand = "zig build";

export const serverConfig = `server {
    data_dir = ".data/server"
    trust_domain = "example.org"
}
`;

export const runCommand = "zpire-server run -config server.conf";

export const healthCommand = "zpire-server healthcheck";

export const healthOutput = "Server is healthy.";

export const bundleCommand = "zpire-server bundle show";

export const versionCommand = "zpire-server --version";

export const versionLine = "zpire-server 0.0.0";

export const spiffeCommand = "zpire-server bundle show -format spiffe";
