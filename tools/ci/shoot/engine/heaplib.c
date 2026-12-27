/* Работа с памятью: занять, пометить, проверить метку, отпустить. Собирается дважды - в саму программу и в связку. */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* Откуда у этого кода malloc. */
void NAME(whose)(const char *who) {
	Dl_info i;
	void *volatile p = (void *)malloc;
	printf("%s: malloc из %s\n", who, dladdr(p, &i) && i.dli_fname ? i.dli_fname : "?");
}

/* rounds раз набрать до 300 блоков по 0.5-60 КБ и всё отпустить: куча растёт и подрезается. Отдаёт, сколько меток испорчено. */
long NAME(work)(int rounds, unsigned seed) {
	enum { N = 300 };
	static __thread unsigned char *p[N];
	static __thread size_t n[N];
	long bad = 0;
	unsigned char tag = (unsigned char)(seed * 37 + 11);
	for (int r = 0; r < rounds; r++) {
		for (int i = 0; i < N; i++) {
			n[i] = 512 + rand_r(&seed) % 60000;
			p[i] = malloc(n[i]);
			memset(p[i], tag, n[i]);
		}
		for (int i = 0; i < N; i++) {
			for (size_t k = 0; k < n[i]; k += 64)
				if (p[i][k] != tag) {
					bad++;
					break;
				}
			free(p[i]);
		}
	}
	return bad;
}
