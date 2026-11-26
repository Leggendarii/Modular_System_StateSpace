function check_steady_state(SYS, parameters, conv, line, grid, amp)

if ~isstable(SYS)
    error('SYS non è stabile: il guadagno a regime non è affidabile.');
end

k = parameters.Converters(1).S_nom / parameters.System.P_base;
tol = 1e-6;

%% Test 1: coerenza dei punti di lavoro ai morsetti

mismatch = [
    conv.vin_d_s - line.vin_d_s
    conv.vin_q_s - line.vin_q_s
    k*conv.iout_d_s - line.iin_d_s
    k*conv.iout_q_s - line.iin_q_s
    line.vout_d_s - grid.vin_d_s
    line.vout_q_s - grid.vin_q_s
    line.iout_d_s - grid.ig_d_s
    line.iout_q_s - grid.ig_q_s
    ];

fprintf('Test 1 - mismatch massimo OP: %.3e pu\n', norm(mismatch, inf));
if norm(mismatch, inf) > tol
    error('Test 1 fallito: punti di lavoro non coerenti.');
end

%% Test 2: bilancio incrementale di potenza

signals = {'Ic_d','Ic_q','Ig_d','Ig_q', ...
    'Vc_d','Vc_q','Vg_d','Vg_q'};

dy = dcgain(SYS(signals, {'Pref'})) * amp;

dP_poc = k * amp;

dP_in = line.vin_d_s*dy(1) + line.vin_q_s*dy(2) ...
    + line.iin_d_s*dy(5) + line.iin_q_s*dy(6);

dP_out = line.vout_d_s*dy(3) + line.vout_q_s*dy(4) ...
    + line.iout_d_s*dy(7) + line.iout_q_s*dy(8);

dP_loss_RL2 = 2*parameters.Converters(1).R_vsc2 * ...
    (conv.iout_d_s*dy(1) + conv.iout_q_s*dy(2));

dV = (dy(5) + 1i*dy(6)) - (dy(7) + 1i*dy(8));
Z = parameters.Lines(1).R_line + 1i*parameters.Lines(1).L_line;
dIL = dV / Z;

dP_loss_line = 2*parameters.Lines(1).R_line * ...
    (line.iL_d_s*real(dIL) + line.iL_q_s*imag(dIL));

residuals = [
    dP_poc - dP_in - dP_loss_RL2
    dP_in - dP_out - dP_loss_line
    ];

fprintf('Test 2 - ΔP Vpoc:           %.8g pu\n', dP_poc);
fprintf('         ΔP ingresso linea: %.8g pu\n', dP_in);
fprintf('         ΔP uscita linea:   %.8g pu\n', dP_out);
fprintf('         residui:           %.3e, %.3e pu\n', residuals);

if norm(residuals, inf) > tol
    error('Test 2 fallito: bilancio incrementale non rispettato.');
end

fprintf('Entrambi i test superati.\n');
end
