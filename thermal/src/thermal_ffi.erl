-module(thermal_ffi).

-export([
    print_escpos/6,
    list_devices/0,
    list_devices_text/0,
    list_devices_with_names/0,
    list_devices_with_names_text/0,
    list_devices_report_text/0,
    list_likely_printers/0,
    list_likely_printers_text/0
]).

-type endpoint_info() :: #{
    address := integer(),
    address_hex := binary(),
    direction := in | out,
    transfer_type := control | isochronous | bulk | interrupt,
    attributes := integer(),
    attributes_hex := binary(),
    max_packet_size := integer() | undefined,
    interval := integer() | undefined
}.

-type interface_info() :: #{
    interface := integer(),
    setting := integer(),
    class_code := integer(),
    sub_class_code := integer(),
    protocol_code := integer(),
    endpoints := [endpoint_info()]
}.

-type device_info() :: #{
    vendor_id := integer(),
    product_id := integer(),
    class_code := integer() | undefined,
    sub_class_code := integer() | undefined,
    protocol_code := integer() | undefined,
    bus_number := integer() | undefined,
    port_number := integer() | undefined,
    port_path := [integer()] | undefined,
    device_address := integer() | undefined,
    speed := low | full | high | super | super_plus | unknown | undefined,
    usb_version := integer() | undefined,
    device_version := integer() | undefined,
    num_configurations := integer() | undefined,
    manufacturer := binary() | undefined,
    product := binary() | undefined,
    serial_number := binary() | undefined,
    interfaces := [interface_info()]
}.

-type likely_printer_info() :: #{
    vendor_id := integer(),
    product_id := integer(),
    class_code := integer() | undefined,
    confidence := high | medium | low,
    reason := binary(),
    interface := integer(),
    endpoint := integer(),
    endpoint_hex := binary(),
    bus_number := integer() | undefined,
    device_address := integer() | undefined
}.

-spec print_escpos(integer(), integer(), integer(), integer(), integer(), binary()) ->
    {ok, nil} | {error, binary()}.
print_escpos(VendorId, ProductId, Interface, Endpoint, Timeout, Data)
    when is_integer(VendorId),
         is_integer(ProductId),
         is_integer(Interface),
         is_integer(Endpoint),
         is_integer(Timeout),
         is_binary(Data) ->
    case find_device(VendorId, ProductId) of
        {ok, Device} ->
            print_to_device(Device, Interface, Endpoint, Timeout, Data);
        {error, Reason} ->
            {error, format_error(Reason)}
    end.

-spec list_devices() -> {ok, [device_info()]} | {error, binary()}.
list_devices() ->
    case usb:get_device_list() of
        {ok, Devices} ->
            {ok, [device_info(Device) || Device <- Devices]};
        {error, Reason} ->
            {error, format_error({usb_get_device_list_failed, Reason})}
    end.

-spec list_devices_text() -> {ok, binary()} | {error, binary()}.
list_devices_text() ->
    case list_devices() of
        {ok, Devices} ->
            {ok, unicode:characters_to_binary(io_lib:format("~p", [Devices]))};
        {error, Reason} ->
            {error, Reason}
    end.

-spec list_devices_with_names() -> {ok, [device_info()]} | {error, binary()}.
list_devices_with_names() ->
    case usb:get_device_list() of
        {ok, Devices} ->
            {ok, [device_info_with_names(Device) || Device <- Devices]};
        {error, Reason} ->
            {error, format_error({usb_get_device_list_failed, Reason})}
    end.

-spec list_devices_with_names_text() -> {ok, binary()} | {error, binary()}.
list_devices_with_names_text() ->
    case list_devices_with_names() of
        {ok, Devices} ->
            {ok, unicode:characters_to_binary(io_lib:format("~p", [Devices]))};
        {error, Reason} ->
            {error, Reason}
    end.

-spec list_devices_report_text() -> {ok, binary()} | {error, binary()}.
list_devices_report_text() ->
    case list_devices_with_names() of
        {ok, Devices} ->
            {ok, format_devices_report(Devices)};
        {error, Reason} ->
            {error, Reason}
    end.

-spec list_likely_printers() -> {ok, [likely_printer_info()]} | {error, binary()}.
list_likely_printers() ->
    case list_devices() of
        {ok, Devices} ->
            {ok, likely_printers(Devices)};
        {error, Reason} ->
            {error, Reason}
    end.

-spec list_likely_printers_text() -> {ok, binary()} | {error, binary()}.
list_likely_printers_text() ->
    case list_likely_printers() of
        {ok, Devices} ->
            {ok, unicode:characters_to_binary(io_lib:format("~p", [Devices]))};
        {error, Reason} ->
            {error, Reason}
    end.

find_device(VendorId, ProductId) ->
    case usb:get_device_list() of
        {ok, Devices} ->
            find_device_in_list(Devices, VendorId, ProductId);
        {error, Reason} ->
            {error, {usb_get_device_list_failed, Reason}}
    end.

find_device_in_list([], VendorId, ProductId) ->
    {error, {device_not_found, VendorId, ProductId}};
find_device_in_list([Device | Rest], VendorId, ProductId) ->
    case usb:get_device_descriptor(Device) of
        {ok, #{vendor_id := VendorId, product_id := ProductId}} ->
            {ok, Device};
        {ok, _OtherDescriptor} ->
            find_device_in_list(Rest, VendorId, ProductId);
        {error, _Reason} ->
            find_device_in_list(Rest, VendorId, ProductId)
    end.

print_to_device(Device, Interface, Endpoint, Timeout, Data) ->
    case usb:open_device(Device) of
        {ok, Handle} ->
            try
                maybe_detach_kernel_driver(Handle, Interface),
                case usb:claim_interface(Handle, Interface) of
                    ok ->
                        try
                            case usb:write_bulk(Handle, Endpoint, Data, Timeout) of
                                {ok, _BytesWritten} ->
                                    {ok, nil};
                                {error, timeout, BytesWritten} ->
                                    {error, format_error({usb_write_timeout, BytesWritten})};
                                {error, Reason} ->
                                    {error, format_error({usb_write_bulk_failed, Reason})}
                            end
                        after
                            maybe_release_interface(Handle, Interface)
                        end;
                    {error, Reason} ->
                        {error, format_error({usb_claim_interface_failed, Reason})}
                end
            after
                maybe_close_device(Handle)
            end;
        {error, Reason} ->
            {error, format_error({usb_open_device_failed, Reason})}
    end.

maybe_detach_kernel_driver(Handle, Interface) ->
    case usb:detach_kernel_driver(Handle, Interface) of
        ok -> ok;
        {error, not_supported} -> ok;
        {error, not_found} -> ok;
        {error, _Reason} -> ok
    end.

maybe_release_interface(Handle, Interface) ->
    case usb:release_interface(Handle, Interface) of
        ok -> ok;
        {error, _Reason} -> ok
    end.

maybe_close_device(Handle) ->
    case usb:close_device(Handle) of
        ok -> ok;
        {error, _Reason} -> ok
    end.

device_info(Device) ->
    Descriptor = maybe_ok_map(usb:get_device_descriptor(Device)),
    VendorId = maps:get(vendor_id, Descriptor, -1),
    ProductId = maps:get(product_id, Descriptor, -1),
    NumConfigurations = maps:get(num_configurations, Descriptor, 0),
    ConfigDescriptors = get_config_descriptors(Device, NumConfigurations),
    #{
        vendor_id => VendorId,
        product_id => ProductId,
        class_code => maps:get(class_code, Descriptor, undefined),
        sub_class_code => maps:get(sub_class_code, Descriptor, undefined),
        protocol_code => maps:get(protocol_code, Descriptor, undefined),
        bus_number => maybe_ok_value(usb:get_bus_number(Device)),
        port_number => maybe_ok_value(usb:get_port_number(Device)),
        port_path => maybe_ok_value(usb:get_port_numbers(Device)),
        device_address => maybe_ok_value(usb:get_device_address(Device)),
        speed => maybe_ok_value(usb:get_device_speed(Device)),
        usb_version => maps:get(usb_version, Descriptor, undefined),
        device_version => maps:get(device_version, Descriptor, undefined),
        num_configurations => maps:get(num_configurations, Descriptor, undefined),
        manufacturer => undefined,
        product => undefined,
        serial_number => undefined,
        interfaces => config_interfaces(ConfigDescriptors)
    }.

device_info_with_names(Device) ->
    maps:merge(device_info(Device), read_device_strings(Device)).

read_device_strings(Device) ->
    Descriptor = maybe_ok_map(usb:get_device_descriptor(Device)),
    ManufacturerIndex = maps:get(manufacturer_string_index, Descriptor, 0),
    ProductIndex = maps:get(product_string_index, Descriptor, 0),
    SerialIndex = maps:get(serial_number_string_index, Descriptor, 0),
    case usb:open_device(Device) of
        {ok, Handle} ->
            try
                LangId = get_lang_id(Handle),
                #{
                    manufacturer => read_string_descriptor(Handle, ManufacturerIndex, LangId),
                    product => read_string_descriptor(Handle, ProductIndex, LangId),
                    serial_number => read_string_descriptor(Handle, SerialIndex, LangId)
                }
            after
                maybe_close_device(Handle)
            end;
        {error, _Reason} ->
            #{manufacturer => undefined, product => undefined, serial_number => undefined}
    end.

get_lang_id(Handle) ->
    case usb:read_control(Handle, 16#80, 16#06, (16#03 bsl 8) bor 0, 0, 255, 1000) of
        {ok, DescriptorBin} ->
            parse_lang_id(DescriptorBin);
        {error, _Reason} ->
            16#0409
    end.

parse_lang_id(<<Len:8, 16#03:8, Rest/binary>>) when Len >= 4 ->
    DataLen = min(byte_size(Rest), Len - 2),
    case DataLen >= 2 of
        true ->
            <<LangId:16/little, _/binary>> = binary:part(Rest, 0, DataLen),
            LangId;
        false ->
            16#0409
    end;
parse_lang_id(_) ->
    16#0409.

read_string_descriptor(_Handle, Index, _LangId) when Index =< 0 ->
    undefined;
read_string_descriptor(Handle, Index, LangId) ->
    Value = (16#03 bsl 8) bor Index,
    case usb:read_control(Handle, 16#80, 16#06, Value, LangId, 255, 1000) of
        {ok, DescriptorBin} ->
            decode_string_descriptor(DescriptorBin);
        {error, _Reason} ->
            undefined
    end.

decode_string_descriptor(<<Len:8, 16#03:8, Rest/binary>>) when Len >= 2 ->
    Utf16Len = min(byte_size(Rest), Len - 2),
    EvenLen = Utf16Len - (Utf16Len rem 2),
    case EvenLen > 0 of
        true ->
            Utf16 = binary:part(Rest, 0, EvenLen),
            try
                unicode:characters_to_binary(Utf16, {utf16, little})
            catch
                _:_ -> undefined
            end;
        false ->
            undefined
    end;
decode_string_descriptor(_) ->
    undefined.

likely_printers(Devices) ->
    lists:foldr(
        fun(Device, Acc) ->
            case likely_printer(Device) of
                false -> Acc;
                Printer -> [Printer | Acc]
            end
        end,
        [],
        Devices
    ).

likely_printer(Device) ->
    case first_bulk_out(Device) of
        undefined ->
            false;
        #{interface := Interface, endpoint := Endpoint} ->
            ClassCode = maps:get(class_code, Device, undefined),
            Confidence = confidence(ClassCode, has_bulk_in(Device)),
            #{
                vendor_id => maps:get(vendor_id, Device, -1),
                product_id => maps:get(product_id, Device, -1),
                class_code => ClassCode,
                confidence => Confidence,
                reason => reason(Confidence, ClassCode),
                interface => Interface,
                endpoint => Endpoint,
                endpoint_hex => to_hex(Endpoint),
                bus_number => maps:get(bus_number, Device, undefined),
                device_address => maps:get(device_address, Device, undefined)
            }
    end.

first_bulk_out(Device) ->
    first_matching_endpoint(Device, out, bulk).

has_bulk_in(Device) ->
    case first_matching_endpoint(Device, in, bulk) of
        undefined -> false;
        _ -> true
    end.

first_matching_endpoint(Device, Direction, TransferType) ->
    Interfaces = maps:get(interfaces, Device, []),
    first_matching_interface(Interfaces, Direction, TransferType).

first_matching_interface([], _Direction, _TransferType) ->
    undefined;
first_matching_interface([#{interface := Interface, endpoints := Endpoints} | Rest], Direction, TransferType) ->
    case first_endpoint(Endpoints, Direction, TransferType) of
        undefined -> first_matching_interface(Rest, Direction, TransferType);
        Endpoint -> #{interface => Interface, endpoint => Endpoint}
    end.

first_endpoint([], _Direction, _TransferType) ->
    undefined;
first_endpoint([Endpoint | Rest], Direction, TransferType) ->
    case {maps:get(direction, Endpoint, undefined), maps:get(transfer_type, Endpoint, undefined)} of
        {Direction, TransferType} -> maps:get(address, Endpoint);
        _ -> first_endpoint(Rest, Direction, TransferType)
    end.

confidence(7, _HasBulkIn) ->
    high;
confidence(_ClassCode, true) ->
    medium;
confidence(_ClassCode, false) ->
    low.

reason(high, 7) ->
    <<"usb_class_printer_and_bulk_out">>;
reason(medium, _ClassCode) ->
    <<"bulk_out_and_bulk_in_endpoints">>;
reason(low, _ClassCode) ->
    <<"bulk_out_endpoint_only">>.

format_devices_report([]) ->
    <<"No USB devices found">>;
format_devices_report(Devices) ->
    Lines = lists:join("\n\n", [format_one_device(D) || D <- Devices]),
    unicode:characters_to_binary(Lines).

format_one_device(Device) ->
    Header = io_lib:format(
        "VID:PID ~s:~s  bus=~p addr=~p speed=~p",
        [
            to_hex4(maps:get(vendor_id, Device, 0)),
            to_hex4(maps:get(product_id, Device, 0)),
            maps:get(bus_number, Device, undefined),
            maps:get(device_address, Device, undefined),
            maps:get(speed, Device, undefined)
        ]
    ),
    Name = io_lib:format(
        "name: manufacturer=~ts product=~ts serial=~ts",
        [
            display_name(maps:get(manufacturer, Device, undefined)),
            display_name(maps:get(product, Device, undefined)),
            display_name(maps:get(serial_number, Device, undefined))
        ]
    ),
    Details = io_lib:format(
        "class/sub/proto=~p/~p/~p usb=~s device=~s port=~p path=~p",
        [
            maps:get(class_code, Device, undefined),
            maps:get(sub_class_code, Device, undefined),
            maps:get(protocol_code, Device, undefined),
            bcd_version(maps:get(usb_version, Device, undefined)),
            bcd_version(maps:get(device_version, Device, undefined)),
            maps:get(port_number, Device, undefined),
            maps:get(port_path, Device, undefined)
        ]
    ),
    InterfaceLines = format_interfaces(maps:get(interfaces, Device, [])),
    lists:flatten([Header, "\n", Name, "\n", Details, "\n", InterfaceLines]).

format_interfaces([]) ->
    "interfaces: none";
format_interfaces(Interfaces) ->
    Header = "interfaces:",
    Body = lists:join("\n", [format_one_interface(I) || I <- Interfaces]),
    [Header, "\n", Body].

format_one_interface(Interface) ->
    Prefix = io_lib:format(
        "  - if=~p alt=~p class/sub/proto=~p/~p/~p",
        [
            maps:get(interface, Interface, undefined),
            maps:get(setting, Interface, undefined),
            maps:get(class_code, Interface, undefined),
            maps:get(sub_class_code, Interface, undefined),
            maps:get(protocol_code, Interface, undefined)
        ]
    ),
    Endpoints = maps:get(endpoints, Interface, []),
    EndpointLines = case Endpoints of
        [] -> "\n    endpoints: none";
        _ -> ["\n", lists:join("\n", [format_one_endpoint(E) || E <- Endpoints])]
    end,
    [Prefix, EndpointLines].

format_one_endpoint(Endpoint) ->
    io_lib:format(
        "    * ep=~ts (~p ~p) attrs=~ts mps=~p interval=~p",
        [
            maps:get(address_hex, Endpoint, <<"0x00">>),
            maps:get(direction, Endpoint, undefined),
            maps:get(transfer_type, Endpoint, undefined),
            maps:get(attributes_hex, Endpoint, <<"0x00">>),
            maps:get(max_packet_size, Endpoint, undefined),
            maps:get(interval, Endpoint, undefined)
        ]
    ).

display_name(undefined) ->
    <<"-">>;
display_name(Bin) when is_binary(Bin) ->
    Bin;
display_name(Other) ->
    unicode:characters_to_binary(io_lib:format("~p", [Other])).

bcd_version(undefined) ->
    "-";
bcd_version(Bcd) when is_integer(Bcd), Bcd >= 0 ->
    io_lib:format("~B.~2..0B", [Bcd bsr 8, Bcd band 16#ff]);
bcd_version(_) ->
    "-".

maybe_ok_map({ok, Map}) when is_map(Map) ->
    Map;
maybe_ok_map(_) ->
    #{}.

maybe_ok_value({ok, Value}) ->
    Value;
maybe_ok_value(_) ->
    undefined.

get_config_descriptors(Device, NumConfigurations) when is_integer(NumConfigurations), NumConfigurations > 0 ->
    get_config_descriptors(Device, 0, NumConfigurations, []);
get_config_descriptors(_Device, _NumConfigurations) ->
    [].

get_config_descriptors(_Device, Index, Max, Acc) when Index >= Max ->
    lists:reverse(Acc);
get_config_descriptors(Device, Index, Max, Acc) ->
    case usb:get_config_descriptor(Device, Index) of
        {ok, Config} when is_map(Config) ->
            get_config_descriptors(Device, Index + 1, Max, [Config | Acc]);
        _ ->
            get_config_descriptors(Device, Index + 1, Max, Acc)
    end.

config_interfaces(ConfigDescriptors) ->
    lists:reverse(
        lists:foldl(
            fun(Config, Acc) ->
                Interfaces = maps:get(interfaces, Config, []),
                collect_interfaces(Interfaces, Acc)
            end,
            [],
            ConfigDescriptors
        )
    ).

collect_interfaces([], Acc) ->
    Acc;
collect_interfaces([Interface | Rest], Acc) ->
    AltSettings = maps:get(alt_settings, Interface, []),
    NextAcc = collect_alt_settings(AltSettings, Acc),
    collect_interfaces(Rest, NextAcc).

collect_alt_settings([], Acc) ->
    Acc;
collect_alt_settings([AltSetting | Rest], Acc) ->
    InterfaceNumber = maps:get(interface_number, AltSetting, -1),
    Endpoints = maps:get(endpoints, AltSetting, []),
    InterfaceInfo = #{
        interface => InterfaceNumber,
        setting => maps:get(setting_number, AltSetting, -1),
        class_code => maps:get(class_code, AltSetting, -1),
        sub_class_code => maps:get(sub_class_code, AltSetting, -1),
        protocol_code => maps:get(protocol_code, AltSetting, -1),
        endpoints => [endpoint_info(Ep) || Ep <- Endpoints]
    },
    collect_alt_settings(Rest, [InterfaceInfo | Acc]).

endpoint_info(Endpoint) ->
    Address = maps:get(address, Endpoint, 0),
    Attributes = maps:get(attributes, Endpoint, 0),
    #{
        address => Address,
        address_hex => to_hex(Address),
        direction => endpoint_direction(Address),
        transfer_type => transfer_type(Attributes),
        attributes => Attributes,
        attributes_hex => to_hex(Attributes),
        max_packet_size => maps:get(max_packet_size, Endpoint, undefined),
        interval => maps:get(interval, Endpoint, undefined)
    }.

endpoint_direction(Address) when (Address band 16#80) =:= 16#80 ->
    in;
endpoint_direction(_Address) ->
    out.

transfer_type(Attributes) ->
    case Attributes band 16#03 of
        0 -> control;
        1 -> isochronous;
        2 -> bulk;
        3 -> interrupt
    end.

to_hex(Value) ->
    list_to_binary(io_lib:format("0x~2.16.0B", [Value])).

to_hex4(Value) ->
    list_to_binary(io_lib:format("~4.16.0B", [Value band 16#ffff])).

format_error(Term) ->
    unicode:characters_to_binary(io_lib:format("~p", [Term])).
