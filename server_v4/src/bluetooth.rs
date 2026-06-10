use tokio::sync::mpsc;
use windows::core::Result;
use windows::Devices::Bluetooth::Rfcomm::{RfcommServiceId, RfcommServiceProvider};
use windows::Devices::Bluetooth::BluetoothDevice;
use windows::Foundation::TypedEventHandler;
use windows::Networking::Sockets::{
    StreamSocket, StreamSocketListener,
    StreamSocketListenerConnectionReceivedEventArgs,
};
use windows::Storage::Streams::{DataWriter, IBuffer};

pub struct BluetoothServer {
    _provider: RfcommServiceProvider,
    _listener: StreamSocketListener,
}

pub async fn start_rfcomm_server()
    -> Result<(BluetoothServer, mpsc::UnboundedReceiver<StreamSocket>)>
{
    let (tx, rx) = mpsc::unbounded_channel();

    tracing::info!("Creating RFCOMM service provider for SPP UUID...");
    let service_id = RfcommServiceId::SerialPort()?;
    let provider = match RfcommServiceProvider::CreateAsync(&service_id)?.await {
        Ok(p) => p,
        Err(e) => {
            tracing::error!("CreateAsync failed: {e}");
            return Err(e.into());
        }
    };

    let listener = StreamSocketListener::new()?;

    // Register callback for incoming connections
    listener.ConnectionReceived(&TypedEventHandler::new(
        move |_sender: &Option<StreamSocketListener>,
              args: &Option<StreamSocketListenerConnectionReceivedEventArgs>| {
            if let Some(a) = args {
                if let Ok(socket) = a.Socket() {
                    let _ = tx.send(socket);
                }
            }
            Ok(())
        },
    ))?;

    tracing::info!("Binding listener to service name...");
    if let Err(e) = listener.BindServiceNameAsync(&provider.ServiceId()?.AsString()?)?.await {
        tracing::error!("BindServiceNameAsync failed: {e}");
        return Err(e.into());
    }

    tracing::info!("Starting advertising...");
    if let Err(e) = provider.StartAdvertising(&listener) {
        tracing::error!("StartAdvertising failed: {e}");
        return Err(e.into());
    }

    tracing::info!("Bluetooth RFCOMM server advertising SPP service");

    Ok((
        BluetoothServer {
            _provider: provider,
            _listener: listener,
        },
        rx,
    ))
}
