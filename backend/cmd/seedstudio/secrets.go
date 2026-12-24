package main

import (
	"errors"
	"fmt"
	"sync"

	"github.com/zalando/go-keyring"
)

const keyringService = "dzeroth-seedstudio"

// ErrSecretNotFound is returned by SecretStore.Get when no secret is stored for the given key.
var ErrSecretNotFound = errors.New("secret not found")

// SecretStore abstracts secret storage so production uses the OS keychain (macOS Keychain,
// Windows Credential Manager, Linux Secret Service) while unit tests can use an in-memory store.
type SecretStore interface {
	Get(service, key string) (string, error)
	Set(service, key, value string) error
	Delete(service, key string) error
}

// newDefaultSecretStore constructs the SecretStore used by OpenVault. Tests override it in TestMain
// to avoid requiring a live D-Bus Secret Service daemon in headless Linux CI.
var newDefaultSecretStore = func() SecretStore {
	return NewOSKeyringStore()
}

// OSKeyringStore stores secrets in the platform keychain via github.com/zalando/go-keyring (pure Go, no CGO).
type OSKeyringStore struct{}

func NewOSKeyringStore() *OSKeyringStore { return &OSKeyringStore{} }

func (OSKeyringStore) Get(service, key string) (string, error) {
	val, err := keyring.Get(service, key)
	if errors.Is(err, keyring.ErrNotFound) {
		return "", ErrSecretNotFound
	}
	return val, err
}

func (OSKeyringStore) Set(service, key, value string) error {
	return keyring.Set(service, key, value)
}

func (OSKeyringStore) Delete(service, key string) error {
	err := keyring.Delete(service, key)
	if errors.Is(err, keyring.ErrNotFound) {
		return ErrSecretNotFound
	}
	return err
}

// MemorySecretStore keeps secrets strictly in process memory (never written to disk).
// Used in unit tests and headless emulator testing where no OS keychain daemon is available.
type MemorySecretStore struct {
	mu   sync.RWMutex
	data map[string]string
}

func NewMemorySecretStore() *MemorySecretStore {
	return &MemorySecretStore{data: map[string]string{}}
}

func (m *MemorySecretStore) Get(service, key string) (string, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	v, ok := m.data[service+"\x00"+key]
	if !ok {
		return "", ErrSecretNotFound
	}
	return v, nil
}

func (m *MemorySecretStore) Set(service, key, value string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.data[service+"\x00"+key] = value
	return nil
}

func (m *MemorySecretStore) Delete(service, key string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	k := service + "\x00" + key
	if _, ok := m.data[k]; !ok {
		return ErrSecretNotFound
	}
	delete(m.data, k)
	return nil
}

func accountPasswordKey(env EnvName, accountKey string) string {
	return fmt.Sprintf("account/%s/%s", env, accountKey)
}

func appCheckTokenKey(env EnvName) string {
	return fmt.Sprintf("appcheck/%s", env)
}
