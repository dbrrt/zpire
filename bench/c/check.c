/* Check bench/authority.der with libcrypto: parse, issuer name, validity, signature. */
#include <openssl/x509.h>

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#define ITERS 5000
#define WARMUP 1000
#define SAMPLES 5

static const time_t now_unix = 1700000001;

static long long nowns(void) {
    struct timespec ts;
    if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0) {
        perror("clock_gettime");
        exit(1);
    }
    return (long long)ts.tv_sec * 1000000000LL + (long long)ts.tv_nsec;
}

static int check(const unsigned char *der, long der_len) {
    const unsigned char *p = der;
    X509 *cert = d2i_X509(NULL, &p, der_len);
    if (cert == NULL) return -1;
    if (X509_NAME_cmp(X509_get_issuer_name(cert), X509_get_subject_name(cert)) != 0) {
        X509_free(cert);
        return -1;
    }
    if (ASN1_TIME_cmp_time_t(X509_get0_notBefore(cert), now_unix) > 0) {
        X509_free(cert);
        return -1;
    }
    if (ASN1_TIME_cmp_time_t(X509_get0_notAfter(cert), now_unix) < 0) {
        X509_free(cert);
        return -1;
    }
    EVP_PKEY *key = X509_get0_pubkey(cert);
    int ok = key != NULL && X509_verify(cert, key) == 1;
    X509_free(cert);
    return ok ? 1 : -1;
}

static int cmp_ll(const void *a, const void *b) {
    long long x = *(const long long *)a;
    long long y = *(const long long *)b;
    return (x > y) - (x < y);
}

static unsigned char *read_file(const char *path, long *len) {
    FILE *f = fopen(path, "rb");
    if (f == NULL) return NULL;
    if (fseek(f, 0, SEEK_END) != 0) {
        fclose(f);
        return NULL;
    }
    long n = ftell(f);
    if (n <= 0) {
        fclose(f);
        return NULL;
    }
    rewind(f);
    unsigned char *buf = malloc((size_t)n);
    if (buf == NULL || fread(buf, 1, (size_t)n, f) != (size_t)n) {
        free(buf);
        fclose(f);
        return NULL;
    }
    fclose(f);
    *len = n;
    return buf;
}

int main(void) {
    long der_len = 0;
    unsigned char *der = read_file("bench/authority.der", &der_len);
    if (der == NULL) {
        fprintf(stderr, "bench/authority.der\n");
        return 1;
    }
    unsigned sink = 0;
    if (check(der, der_len) != 1) {
        fprintf(stderr, "authority check failed\n");
        return 1;
    }
    for (int i = 0; i < WARMUP; i++) {
        if (check(der, der_len) != 1) return 1;
        sink++;
    }
    long long timings[SAMPLES];
    for (int s = 0; s < SAMPLES; s++) {
        long long start = nowns();
        for (int i = 0; i < ITERS; i++) {
            if (check(der, der_len) != 1) return 1;
            sink++;
        }
        timings[s] = (nowns() - start) / ITERS;
    }
    if (sink != WARMUP + SAMPLES * ITERS) return 1;
    qsort(timings, SAMPLES, sizeof(timings[0]), cmp_ll);
    printf("OpenSSL,%s,%lld\n", OPENSSL_VERSION_STR, timings[SAMPLES / 2]);
    free(der);
    return 0;
}
