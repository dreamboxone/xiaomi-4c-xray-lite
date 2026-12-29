package main

import (
	"context"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"net/url"
	"os"
	"os/signal"
	"strconv"
	"strings"
	"syscall"
	"unicode"

	"github.com/xtls/xray-core/app/dispatcher"
	applog "github.com/xtls/xray-core/app/log"
	"github.com/xtls/xray-core/app/proxyman"
	_ "github.com/xtls/xray-core/app/proxyman/inbound"
	_ "github.com/xtls/xray-core/app/proxyman/outbound"
	"github.com/xtls/xray-core/common/log"
	"github.com/xtls/xray-core/common/net"
	"github.com/xtls/xray-core/common/protocol"
	"github.com/xtls/xray-core/common/serial"
	"github.com/xtls/xray-core/common/uuid"
	"github.com/xtls/xray-core/core"
	"github.com/xtls/xray-core/proxy/dokodemo"
	"github.com/xtls/xray-core/proxy/vless"
	"github.com/xtls/xray-core/proxy/vless/outbound"
	"github.com/xtls/xray-core/transport/internet"
	_ "github.com/xtls/xray-core/transport/internet/headers/noop"
	"github.com/xtls/xray-core/transport/internet/splithttp"
	_ "github.com/xtls/xray-core/transport/internet/tcp"
	"github.com/xtls/xray-core/transport/internet/tls"
	_ "github.com/xtls/xray-core/transport/internet/udp"
	"github.com/xtls/xray-core/transport/internet/websocket"
)

const maxConfigSize = 16384

type linkConfig struct {
	Link string `json:"link"`
}

func main() {
	if err := command(os.Args[1:]); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}

func command(args []string) error {
	if len(args) == 1 && args[0] == "version" {
		fmt.Println("Xray", core.Version(), "Lite")
		return nil
	}
	if len(args) == 1 && args[0] == "prepare" {
		// rpcd supplies a JSON object. Write only the supported setting to disk.
		var request linkConfig
		input, err := readConfig(os.Stdin)
		if err != nil || json.Unmarshal(input, &request) != nil {
			return errors.New("invalid request")
		}
		if _, err := configFromLink(request.Link); err != nil {
			return err
		}
		request.Link = strings.TrimSpace(request.Link)
		return json.NewEncoder(os.Stdout).Encode(request)
	}
	if len(args) == 0 || args[0] != "run" {
		return errors.New("usage: xray version | prepare | run -config FILE [-test] [-ready FILE]")
	}

	options := flag.NewFlagSet("run", flag.ContinueOnError)
	configPath := options.String("config", "", "path to the Xray Lite JSON configuration")
	test := options.Bool("test", false, "validate and initialize without opening listeners")
	ready := options.String("ready", "", "create this file after the listeners start")
	if err := options.Parse(args[1:]); err != nil {
		return err
	}
	input, err := os.Open(*configPath)
	if err != nil {
		return err
	}
	data, err := readConfig(input)
	input.Close()
	if err != nil {
		return err
	}
	config, err := configFromFile(data)
	if err != nil {
		return err
	}

	instance, err := core.New(config)
	if err != nil {
		return err
	}
	defer instance.Close()
	if *test {
		fmt.Println("Configuration OK.")
		return nil
	}

	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	if err := instance.Start(); err != nil {
		return err
	}
	if *ready != "" {
		if err := os.WriteFile(*ready, nil, 0600); err != nil {
			return err
		}
	}
	<-ctx.Done()
	return nil
}

func readConfig(input io.Reader) ([]byte, error) {
	data, err := io.ReadAll(io.LimitReader(input, maxConfigSize+1))
	if err != nil || len(data) > maxConfigSize {
		return nil, errors.New("configuration cannot be read or is too large")
	}
	return data, nil
}

func configFromFile(data []byte) (*core.Config, error) {
	var saved linkConfig
	if err := json.Unmarshal(data, &saved); err != nil {
		return nil, errors.New("invalid configuration JSON")
	}
	if saved.Link != "" {
		return configFromLink(saved.Link)
	}
	return configFromLegacy(data)
}

func configFromLink(link string) (*core.Config, error) {
	u, err := url.Parse(strings.TrimSpace(link))
	if err != nil || u.Scheme != "vless" || u.User == nil || u.Hostname() == "" {
		return nil, errors.New("a vless:// URI with a UUID, host and port is required")
	}
	if _, hasPassword := u.User.Password(); hasPassword {
		return nil, errors.New("VLESS does not accept a password")
	}
	port, err := strconv.ParseUint(u.Port(), 10, 16)
	if err != nil || port == 0 {
		return nil, errors.New("invalid server port")
	}
	q, err := url.ParseQuery(u.RawQuery)
	if err != nil {
		return nil, errors.New("invalid VLESS URI query")
	}
	if !strings.EqualFold(q.Get("security"), "tls") || q.Get("flow") != "" {
		return nil, errors.New("only VLESS with TLS and an empty flow is supported")
	}
	if q.Get("encryption") != "" && q.Get("encryption") != "none" {
		return nil, errors.New("only encryption=none is supported")
	}
	for _, key := range []string{"allowInsecure", "insecure"} {
		switch strings.ToLower(q.Get(key)) {
		case "", "0", "false", "no":
		default:
			return nil, errors.New("TLS certificate verification is required")
		}
	}
	if h := q.Get("headerType"); h != "" && h != "none" {
		return nil, errors.New("custom RAW headers are not supported")
	}
	return makeConfig(profile{
		id: u.User.Username(), host: u.Hostname(), port: uint32(port),
		network: q.Get("type"), serverName: first(q.Get("sni"), q.Get("serverName")),
		fingerprint: q.Get("fp"), alpn: strings.Split(q.Get("alpn"), ","),
		httpHost: q.Get("host"), path: q.Get("path"), mode: first(q.Get("mode"), q.Get("xhttpMode")), extra: q.Get("extra"),
	})
}

// Old releases stored a full Xray JSON document. Import the original UI's
// supported outbound fields and always rebuild the listeners and TLS policy.
func configFromLegacy(data []byte) (*core.Config, error) {
	type httpOptions struct {
		Host string
		Path string
		Mode string
	}
	var old struct {
		Outbounds []struct {
			Protocol string
			Settings struct {
				Vnext []struct {
					Address string
					Port    uint32
					Users   []struct {
						ID         string
						Encryption string
						Flow       string
					}
				}
			}
			StreamSettings struct {
				Network     string
				Security    string
				TLSSettings struct {
					ServerName    string
					Fingerprint   string
					ALPN          []string
					AllowInsecure bool
				}
				WSSettings    httpOptions
				XHTTPSettings httpOptions
			}
		}
	}
	if err := json.Unmarshal(data, &old); err != nil || len(old.Outbounds) == 0 {
		return nil, errors.New("a VLESS link must be configured")
	}
	out := old.Outbounds[0]
	stream := out.StreamSettings
	if out.Protocol != "vless" || stream.Security != "tls" || stream.TLSSettings.AllowInsecure ||
		len(out.Settings.Vnext) != 1 || len(out.Settings.Vnext[0].Users) != 1 {
		return nil, errors.New("legacy configuration is unsupported; save a VLESS TLS link in LuCI")
	}
	server := out.Settings.Vnext[0]
	user := server.Users[0]
	if user.Flow != "" || (user.Encryption != "" && user.Encryption != "none") {
		return nil, errors.New("legacy configuration uses unsupported VLESS options")
	}
	http := stream.WSSettings
	if stream.Network == "xhttp" || stream.Network == "splithttp" {
		http = stream.XHTTPSettings
	}
	return makeConfig(profile{
		id: user.ID, host: server.Address, port: server.Port,
		network: stream.Network, serverName: stream.TLSSettings.ServerName,
		fingerprint: stream.TLSSettings.Fingerprint, alpn: stream.TLSSettings.ALPN,
		httpHost: http.Host, path: http.Path, mode: http.Mode,
	})
}

type profile struct {
	id, host, network, serverName, fingerprint, httpHost, path, mode, extra string
	port                                                                    uint32
	alpn                                                                    []string
}

type xhttpOptions struct {
	postBytes    *splithttp.RangeConfig
	paddingBytes *splithttp.RangeConfig
}

func parseXHTTPExtra(value string) (xhttpOptions, error) {
	var options xhttpOptions
	if value == "" {
		return options, nil
	}
	if len(value) > 1024 {
		return options, errors.New("XHTTP extra is too large")
	}
	var extra struct {
		ScMaxEachPostBytes string `json:"scMaxEachPostBytes"`
		XPaddingBytes      string `json:"xPaddingBytes"`
	}
	decoder := json.NewDecoder(strings.NewReader(value))
	decoder.DisallowUnknownFields()
	if decoder.Decode(&extra) != nil || decoder.Decode(new(any)) != io.EOF {
		return options, errors.New("XHTTP extra must contain only scMaxEachPostBytes and xPaddingBytes as strings")
	}
	var err error
	if extra.ScMaxEachPostBytes != "" {
		options.postBytes, err = parseRange(extra.ScMaxEachPostBytes, 1, 4*1024*1024)
		if err != nil {
			return options, errors.New("invalid XHTTP scMaxEachPostBytes (maximum 4 MiB)")
		}
	}
	if extra.XPaddingBytes != "" {
		options.paddingBytes, err = parseRange(extra.XPaddingBytes, 0, 4096)
		if err != nil {
			return options, errors.New("invalid XHTTP xPaddingBytes (maximum 4096)")
		}
	}
	return options, nil
}

func parseRange(value string, minimum, maximum int64) (*splithttp.RangeConfig, error) {
	parts := strings.Split(value, "-")
	if len(parts) < 1 || len(parts) > 2 {
		return nil, errors.New("invalid range")
	}
	from, err := strconv.ParseInt(parts[0], 10, 32)
	if err != nil || from < minimum || from > maximum {
		return nil, errors.New("invalid range start")
	}
	to := from
	if len(parts) == 2 {
		to, err = strconv.ParseInt(parts[1], 10, 32)
		if err != nil || to < from || to > maximum {
			return nil, errors.New("invalid range end")
		}
	}
	return &splithttp.RangeConfig{From: int32(from), To: int32(to)}, nil
}

func first(values ...string) string {
	for _, value := range values {
		if value != "" {
			return value
		}
	}
	return ""
}

func makeConfig(p profile) (*core.Config, error) {
	id, err := uuid.ParseString(p.id)
	if err != nil || p.id == "" || p.port == 0 || p.port > 65535 || p.host == "" {
		return nil, errors.New("invalid UUID, server or port")
	}
	host := strings.Trim(p.host, "[]")
	serverName := strings.Trim(first(p.serverName, host), "[]")
	for _, value := range []string{host, serverName, p.httpHost, p.path} {
		if strings.ContainsFunc(value, unicode.IsControl) {
			return nil, errors.New("invalid control character in transport settings")
		}
	}
	fingerprint := first(p.fingerprint, "chrome")
	if tls.GetFingerprint(fingerprint) == nil {
		return nil, errors.New("unsupported TLS fingerprint")
	}
	var alpn []string
	for _, protocol := range p.alpn {
		if protocol = strings.TrimSpace(protocol); protocol != "" {
			alpn = append(alpn, protocol)
		}
	}
	tlsConfig := serial.ToTypedMessage(&tls.Config{
		ServerName: serverName, Fingerprint: fingerprint, NextProtocol: alpn,
	})
	stream := &internet.StreamConfig{
		SecurityType: tlsConfig.Type, SecuritySettings: []*serial.TypedMessage{tlsConfig},
	}
	path := first(p.path, "/")
	if p.extra != "" && !strings.EqualFold(p.network, "xhttp") && !strings.EqualFold(p.network, "splithttp") {
		return nil, errors.New("XHTTP extra requires type=xhttp")
	}
	switch strings.ToLower(p.network) {
	case "", "tcp", "raw":
		stream.ProtocolName = "tcp"
	case "ws", "websocket":
		wsURL, err := url.Parse(path)
		if err != nil || !strings.HasPrefix(path, "/") {
			return nil, errors.New("invalid WebSocket path")
		}
		q := wsURL.Query()
		var earlyData uint64
		if q.Has("ed") {
			earlyData, err = strconv.ParseUint(q.Get("ed"), 10, 32)
			if err != nil {
				return nil, errors.New("invalid WebSocket early data")
			}
			q.Del("ed")
			wsURL.RawQuery = q.Encode()
		}
		stream.ProtocolName = "websocket"
		stream.TransportSettings = []*internet.TransportConfig{{
			ProtocolName: stream.ProtocolName,
			Settings:     serial.ToTypedMessage(&websocket.Config{Host: p.httpHost, Path: wsURL.String(), Ed: uint32(earlyData)}),
		}}
	case "xhttp", "splithttp":
		mode := first(p.mode, "auto")
		switch mode {
		case "auto", "packet-up", "stream-up", "stream-one":
		default:
			return nil, errors.New("unsupported XHTTP mode")
		}
		if !strings.HasPrefix(path, "/") {
			return nil, errors.New("invalid XHTTP path")
		}
		xhttpOptions, err := parseXHTTPExtra(p.extra)
		if err != nil {
			return nil, err
		}
		stream.ProtocolName = "splithttp"
		stream.TransportSettings = []*internet.TransportConfig{{
			ProtocolName: stream.ProtocolName,
			Settings: serial.ToTypedMessage(&splithttp.Config{
				Host: p.httpHost, Path: path, Mode: mode,
				ScMaxEachPostBytes: xhttpOptions.postBytes, XPaddingBytes: xhttpOptions.paddingBytes,
				XPaddingKey: "x_padding", XPaddingHeader: "X-Padding",
				XPaddingPlacement: "queryInHeader", XPaddingMethod: "repeat-x",
				UplinkHTTPMethod: "POST", UplinkDataPlacement: splithttp.PlacementAuto,
				UplinkDataKey: "X-Data", SessionPlacement: "path", SeqPlacement: "path",
				Xmux: &splithttp.XmuxConfig{
					MaxConcurrency:   &splithttp.RangeConfig{From: 1, To: 1},
					HMaxRequestTimes: &splithttp.RangeConfig{From: 600, To: 900},
					HMaxReusableSecs: &splithttp.RangeConfig{From: 1800, To: 3000},
				},
			}),
		}}
	default:
		return nil, errors.New("only RAW, WebSocket and XHTTP transports are supported")
	}
	return &core.Config{
		App: []*serial.TypedMessage{
			serial.ToTypedMessage(&applog.Config{ErrorLogType: applog.LogType_Console, ErrorLogLevel: log.Severity_Warning}),
			serial.ToTypedMessage(&dispatcher.Config{}),
			serial.ToTypedMessage(&proxyman.InboundConfig{}),
			serial.ToTypedMessage(&proxyman.OutboundConfig{}),
		},
		Inbound: []*core.InboundHandlerConfig{
			listener("transparent-tcp", 12345, &dokodemo.Config{
				AllowedNetworks: []net.Network{net.Network_TCP}, FollowRedirect: true,
			}),
			listener("dns-in", 1053, &dokodemo.Config{
				AllowedNetworks: []net.Network{net.Network_TCP, net.Network_UDP},
				RewriteAddress:  net.NewIPOrDomain(net.ParseAddress("1.1.1.1")), RewritePort: 53,
			}),
		},
		Outbound: []*core.OutboundHandlerConfig{{
			Tag:            "proxy",
			SenderSettings: serial.ToTypedMessage(&proxyman.SenderConfig{StreamSettings: stream}),
			ProxySettings: serial.ToTypedMessage(&outbound.Config{Vnext: &protocol.ServerEndpoint{
				Address: net.NewIPOrDomain(net.ParseAddress(host)), Port: p.port,
				User: &protocol.User{Account: serial.ToTypedMessage(&vless.Account{Id: id.String(), Encryption: "none"})},
			}}),
		}},
	}, nil
}

func listener(tag string, port uint32, proxy *dokodemo.Config) *core.InboundHandlerConfig {
	receiver := &proxyman.ReceiverConfig{
		Listen:                     net.NewIPOrDomain(net.AnyIP),
		PortList:                   &net.PortList{Range: []*net.PortRange{{From: port, To: port}}},
		ReceiveOriginalDestination: proxy.FollowRedirect,
	}
	if proxy.FollowRedirect {
		receiver.StreamSettings = &internet.StreamConfig{
			SocketSettings: &internet.SocketConfig{Tproxy: internet.SocketConfig_Redirect},
		}
	}
	return &core.InboundHandlerConfig{
		Tag: tag, ReceiverSettings: serial.ToTypedMessage(receiver),
		ProxySettings: serial.ToTypedMessage(proxy),
	}
}
